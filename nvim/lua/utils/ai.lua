local M = {}

local SPLIT_WIDTHS = { 0.35, 0.45, 0.62 }

local function workspace_root()
  return vim.fs.root(0, vim.g.auto_root or { ".git" }) or vim.fn.getcwd()
end

local function active_sidekick_term()
  local ok, Terminal = pcall(require, "sidekick.cli.terminal")
  if not ok then
    return nil
  end
  for _, term in pairs(Terminal.terminals or {}) do
    if term:is_running() then
      return term
    end
  end
  return nil
end

local function active_tool_name()
  local term = active_sidekick_term()
  return (term and term.tool and term.tool.name) or "opencode"
end

--- Find or create the main code editor window (never the Sidekick split or a float).
---@return integer
function M.find_editor_win()
  local is_editor_win = function(win)
    if not win or not vim.api.nvim_win_is_valid(win) then
      return false
    end
    local cfg = vim.api.nvim_win_get_config(win)
    if cfg.relative and cfg.relative ~= "" then
      return false
    end
    local buf = vim.api.nvim_win_get_buf(win)
    local ft = vim.bo[buf].filetype
    local bt = vim.bo[buf].buftype
    if ft == "sidekick_terminal" or ft == "minipick" or ft == "minifiles" or ft == "qf" then
      return false
    end
    if vim.w[win].sidekick_cli ~= nil then
      return false
    end
    return bt == "" or bt == "acwrite" or bt == "help"
  end

  local cur = vim.api.nvim_get_current_win()
  if is_editor_win(cur) then
    return cur
  end

  local alt = vim.fn.win_getid(vim.fn.winnr("#"))
  if is_editor_win(alt) then
    return alt
  end

  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if is_editor_win(win) then
      return win
    end
  end

  vim.cmd("topleft vnew")
  return vim.api.nvim_get_current_win()
end

-- ─── Pinned Sidekick / OpenCode Actions ──────────────────────────────────────

--- Toggle the active Sidekick OpenCode split (hides in 1 press whenever open).
function M.toggle()
  local term = active_sidekick_term()
  if term then
    if term:is_open() then
      term:hide()
    else
      term:focus()
    end
    return
  end
  require("sidekick.cli").toggle({ name = "opencode", focus = true })
end

--- Launch or focus `opencode --continue` to resume the most recent session.
function M.continue_session()
  local term = active_sidekick_term()
  if term then
    term:focus()
    return
  end
  require("sidekick.cli").toggle({ name = "opencode_continue", focus = true })
end

--- Open Sidekick's prompt picker and send the chosen prompt to the active OpenCode session.
function M.prompt()
  local cli = require("sidekick.cli")
  cli.prompt(function(_, text)
    if text then
      cli.send({ name = active_tool_name(), text = text, focus = true })
    end
  end)
end

--- Send the current file reference (`{file}`) to OpenCode.
function M.send_file()
  require("sidekick.cli").send({ name = active_tool_name(), msg = "{file}", focus = true })
end

--- Send the current cursor location or visual selection (`{this}`) to OpenCode.
function M.send_this()
  require("sidekick.cli").send({ name = active_tool_name(), msg = "{this}", focus = true })
end

--- Send a text string directly to the active Sidekick OpenCode session.
---@param text string
---@param opts? { submit?: boolean, focus?: boolean }
function M.send_command(text, opts)
  opts = opts or {}
  require("sidekick.cli").send({
    name = active_tool_name(),
    text = { { { text } } },
    submit = opts.submit ~= false,
    focus = opts.focus ~= false,
  })
end

--- Toggle the active Sidekick terminal window between Right Split and Float (`<A-z>`).
function M.toggle_layout()
  local term = active_sidekick_term()
  if not term then
    vim.notify("OpenCode: no active Sidekick terminal session", vim.log.levels.WARN)
    return
  end
  local next_layout = (term.opts.layout == "float") and "right" or "float"
  term.opts.layout = next_layout
  if term:is_open() then
    term:hide()
    term:focus()
  end
  vim.notify("OpenCode: layout → " .. next_layout, vim.log.levels.INFO)
end

--- Cycle Sidekick right-split width (`35%` -> `45%` -> `62%`) using Neovim 0.13 `nvim_win_resize`.
function M.cycle_width()
  local term = active_sidekick_term()
  if not term then
    vim.notify("OpenCode: no active Sidekick terminal session", vim.log.levels.WARN)
    return
  end
  if term:is_float() then
    term.opts.layout = "right"
    if term:is_open() then
      term:hide()
      term:focus()
    end
    return
  end
  local cur = tonumber(term.opts.split and term.opts.split.width) or 0.45
  local next_w = SPLIT_WIDTHS[1]
  for i, w in ipairs(SPLIT_WIDTHS) do
    if math.abs(cur - w) < 0.03 then
      next_w = SPLIT_WIDTHS[(i % #SPLIT_WIDTHS) + 1]
      break
    end
  end
  term.opts.split = term.opts.split or {}
  term.opts.split.width = next_w
  if term:is_open() and term.win and vim.api.nvim_win_is_valid(term.win) then
    vim.api.nvim_win_resize(term.win, math.floor(vim.o.columns * next_w), -1, { anchor = "right" })
  end
  vim.notify(string.format("OpenCode: split width → %d%%", math.floor(next_w * 100)), vim.log.levels.INFO)
end

-- ─── Quickfix -> OpenCode Bridge (`<leader>aq` / `<leader>aQ`) ───────────────

local function format_qf_entry(item, cwd)
  local fname = item.bufnr and item.bufnr > 0 and vim.api.nvim_buf_get_name(item.bufnr) or item.filename or ""
  local rel = fname
  if fname ~= "" and cwd then
    local ok_r, r = pcall(vim.fs.relpath, cwd, fname)
    if ok_r and r and r ~= "" and r ~= "." then
      rel = r
    end
  end
  local sev_map = { E = "ERROR", W = "WARN", I = "INFO", N = "NOTE" }
  local sev = sev_map[(item.type or ""):upper()] or "ITEM"
  local loc = rel ~= "" and string.format("@%s :L%d", rel, math.max(1, item.lnum or 1)) or "(general)"
  return string.format("- %s [%s]: %s", loc, sev, vim.trim(item.text or ""))
end

--- Send the current Quickfix entry (`all = false`) or all entries (`all = true`) to OpenCode.
---@param all? boolean
function M.send_qf(all)
  local qf = vim.fn.getqflist({ items = 1, idx = 0, title = 1 })
  local items = qf.items or {}
  if #items == 0 then
    vim.notify("OpenCode: Quickfix list is empty", vim.log.levels.WARN)
    return
  end

  local cwd = workspace_root()
  local selected = {}
  if all then
    selected = items
  else
    local idx = qf.idx or 1
    if vim.bo.buftype == "quickfix" then
      idx = vim.api.nvim_win_get_cursor(0)[1]
    end
    idx = math.max(1, math.min(idx, #items))
    selected = { items[idx] }
  end

  local title = (qf.title and qf.title ~= "") and qf.title or "Quickfix"
  local lines = {
    all and string.format("Please inspect and address these %d %s item(s):", #selected, title)
      or string.format("Please inspect and address this %s item:", title),
  }
  for _, item in ipairs(selected) do
    table.insert(lines, format_qf_entry(item, cwd))
  end

  M.send_command(table.concat(lines, "\n") .. "\n", { submit = false, focus = true })
end

-- ─── Terminal File Jumping & Buffer Keymaps ──────────────────────────────────

--- Jump from a `file:///path#L10` or `@path:10` reference in Sidekick terminal to editor.
function M.goto_file_from_terminal()
  local line_str = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1

  local function open_in_editor(filepath, lnum)
    local win = M.find_editor_win()
    vim.api.nvim_set_current_win(win)
    pcall(vim.cmd, "edit " .. vim.fn.fnameescape(filepath))
    if lnum and lnum > 0 then
      pcall(vim.api.nvim_win_set_cursor, win, { lnum, 0 })
      vim.cmd("normal! zz")
    end
    vim.cmd.stopinsert()
  end

  local function try_uri(uri)
    local base, lnum = uri:match("^([^#]+)#L(%d+)")
    local fname = vim.uri.to_fname(base or uri)
    if fname and vim.fn.filereadable(fname) == 1 then
      open_in_editor(fname, tonumber(lnum) or 0)
      return true
    end
    return false
  end

  for s, uri, e in line_str:gmatch("()(file://[^%s%)%]\"'<>]+)()") do
    if col >= s and col <= e and try_uri(uri) then
      return
    end
  end
  local line_uri = line_str:match("(file://[^%s%)%]\"'<>]+)")
  if line_uri and try_uri(line_uri) then
    return
  end

  local cfile = vim.fn.expand("<cfile>"):gsub("^@", "")
  local after = line_str:sub(col)
  local lnum = tonumber(after:match(":(%d+)") or after:match("#L(%d+)")) or 0
  local clean_path = cfile:match("^([^:#]+)") or cfile
  local cwd = workspace_root()
  for _, cand in ipairs({ clean_path, cwd .. "/" .. clean_path, vim.fn.expand(clean_path) }) do
    local full = vim.fn.fnamemodify(cand, ":p")
    if vim.fn.filereadable(full) == 1 then
      return open_in_editor(full, lnum)
    end
  end
  vim.notify("OpenCode: file not found under cursor: " .. tostring(cfile), vim.log.levels.WARN)
end

--- Buffer-local enhancements on every Sidekick terminal buffer.
---@param buf integer
function M.setup_terminal_buffer(buf)
  vim.keymap.set({ "t", "n" }, "<a-z>", M.toggle_layout, { buffer = buf, silent = true, desc = "OpenCode: Toggle Split / Float" })
  vim.keymap.set({ "t", "n" }, "<a-w>", M.cycle_width, { buffer = buf, silent = true, desc = "OpenCode: Cycle Split Width" })
  vim.keymap.set("n", "gf", M.goto_file_from_terminal, { buffer = buf, silent = true, desc = "OpenCode: Open file under cursor" })
  vim.keymap.set("n", "gF", M.goto_file_from_terminal, { buffer = buf, silent = true, desc = "OpenCode: Open file+line under cursor" })
end

function M.setup()
  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("opencode_sidekick_integration", { clear = true }),
    pattern = "sidekick_terminal",
    callback = function(ev)
      M.setup_terminal_buffer(ev.buf)
    end,
  })

  vim.api.nvim_create_user_command("AiContinue", function()
    M.continue_session()
  end, { desc = "Launch or focus Sidekick with `opencode --continue`" })
end

return M
