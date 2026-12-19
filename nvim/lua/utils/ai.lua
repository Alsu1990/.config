local M = {}

local SPLIT_WIDTHS = { 0.35, 0.45, 0.62 }

local function workspace_root()
  return vim.fs.root(0, vim.g.auto_root or { ".git" }) or vim.fn.getcwd()
end

local function to_rel_mention(path, cwd)
  if not path or path == "" then
    return nil
  end
  cwd = cwd or workspace_root()
  local ok_r, rel = pcall(vim.fs.relpath, cwd, path)
  local p = (ok_r and rel and rel ~= "" and rel ~= ".") and rel or path
  return "@" .. p
end

--- Find the currently open Sidekick terminal window in the active tabpage, if any.
---@return integer?
local function find_sidekick_win()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "sidekick_terminal" or vim.w[win].sidekick_cli ~= nil then
      return win
    end
  end
  return nil
end

--- Find the active running Sidekick terminal object, if any.
---@return table?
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

--- Find or create the main code editor window (never the Sidekick split or a float).
---@return integer
local function find_editor_win()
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

M.find_editor_win = find_editor_win

local function refocus_sidekick(sidekick_win)
  local win = (sidekick_win and vim.api.nvim_win_is_valid(sidekick_win)) and sidekick_win or find_sidekick_win()
  if win and vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_set_current_win(win)
    vim.cmd.startinsert()
  end
end

-- ─── MiniPick `@file` / `@buffer` Pickers ────────────────────────────────────

--- Open `MiniPick` for project files or listed buffers and pass `@rel/path ` mentions to `on_pick`.
--- Supports single `<CR>` as well as `<C-x>` multi-mark + `<M-CR>`.
---@param kind "files"|"buffers"
---@param on_pick fun(text: string)
---@param opts? { cwd?: string, on_cancel?: fun() }
function M.pick_mentions(kind, on_pick, opts)
  opts = opts or {}
  local MiniPick = require("mini.pick")
  local cwd = opts.cwd or workspace_root()
  local handled = false

  local function emit_paths(paths)
    local mentions = {}
    for _, p in ipairs(paths) do
      local m = to_rel_mention(p, cwd)
      if m then
        table.insert(mentions, m)
      end
    end
    if #mentions > 0 then
      handled = true
      vim.schedule(function()
        on_pick(table.concat(mentions, " ") .. " ")
      end)
    end
  end

  local function finish_if_cancelled()
    if not handled and opts.on_cancel then
      vim.schedule(opts.on_cancel)
    end
  end

  if kind == "buffers" then
    local items = {}
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(b) and vim.bo[b].buflisted and vim.bo[b].buftype == "" then
        local name = vim.api.nvim_buf_get_name(b)
        if name ~= "" then
          local rel = to_rel_mention(name, cwd) or name
          table.insert(items, { bufnr = b, path = name, text = rel:gsub("^@", "") })
        end
      end
    end
    if #items == 0 then
      vim.notify("OpenCode: no listed file buffers to attach", vim.log.levels.WARN)
      finish_if_cancelled()
      return
    end
    MiniPick.start({
      source = {
        name = "󰚩 Attach Buffer(s) → OpenCode (<CR> one • <C-x>+<M-CR> multi)",
        items = items,
        choose = function(item)
          if item then
            emit_paths({ item.path })
          end
        end,
        choose_marked = function(marked)
          local paths = {}
          for _, it in ipairs(marked or {}) do
            table.insert(paths, it.path)
          end
          emit_paths(paths)
        end,
      },
    })
    finish_if_cancelled()
    return
  end

  MiniPick.builtin.files({}, {
    source = {
      cwd = cwd,
      name = "󰚩 Attach File(s) → OpenCode (<CR> one • <C-x>+<M-CR> multi)",
      choose = function(item)
        if type(item) == "string" then
          emit_paths({ cwd .. "/" .. item })
        elseif type(item) == "table" and item.path then
          emit_paths({ item.path })
        end
      end,
      choose_marked = function(marked)
        local paths = {}
        for _, it in ipairs(marked or {}) do
          if type(it) == "string" then
            table.insert(paths, cwd .. "/" .. it)
          elseif type(it) == "table" and it.path then
            table.insert(paths, it.path)
          end
        end
        emit_paths(paths)
      end,
    },
  })
  finish_if_cancelled()
end

--- Sidekick terminal action powering `<A-f>` / `<A-b>` with `MiniPick`.
---@param kind "files"|"buffers"
---@param terminal table
function M.sidekick_pick(kind, terminal)
  vim.cmd.stopinsert()
  vim.schedule(function()
    M.pick_mentions(kind, function(text)
      terminal.normal_mode = false
      terminal:send(text)
      terminal:focus()
    end, {
      cwd = terminal.cwd or workspace_root(),
      on_cancel = function()
        terminal:focus()
      end,
    })
  end)
end

-- ─── Pinned OpenCode Sidekick Actions & Custom Contexts ──────────────────────

--- Toggle the pinned `opencode` Sidekick split (never prompts across other CLI tools).
function M.toggle()
  local term = active_sidekick_term()
  if term then
    if term:is_open() then
      if term:is_focused() then
        term:hide()
      else
        term:focus()
      end
    else
      term:focus()
    end
    return
  end
  require("sidekick.cli").toggle({ name = "opencode", focus = true })
end

--- Launch or focus `opencode --continue` to resume the most recent session in this repo.
function M.continue_session()
  local term = active_sidekick_term()
  if term then
    term:focus()
    return
  end
  require("sidekick.cli").toggle({ name = "opencode_continue", focus = true })
end

--- Open Sidekick's prompt picker, always sending the chosen prompt to `opencode`.
function M.prompt()
  local cli = require("sidekick.cli")
  cli.prompt(function(_, text)
    if text then
      cli.send({ name = "opencode", text = text, focus = true })
    end
  end)
end

--- Send the current file reference (including `gitreview://` buffers) directly to `opencode`.
function M.send_file()
  require("sidekick.cli").send({ name = "opencode", msg = "{file}", focus = true })
end

--- Send a text string directly to the active Sidekick `opencode` session.
---@param text string
---@param opts? { submit?: boolean, focus?: boolean }
function M.send_command(text, opts)
  opts = opts or {}
  local term = active_sidekick_term()
  require("sidekick.cli").send({
    name = (term and term.tool and term.tool.name) or "opencode",
    text = { { { text } } },
    submit = opts.submit ~= false,
    focus = opts.focus ~= false,
  })
end

--- Cycle Sidekick right-split width (`35%` -> `45%` -> `62%`) without leaving the terminal (`<A-w>`).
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
    vim.api.nvim_win_set_width(term.win, math.floor(vim.o.columns * next_w))
  end
  vim.notify(string.format("OpenCode: split width → %d%%", math.floor(next_w * 100)), vim.log.levels.INFO)
end

--- Toggle the active Sidekick terminal window between the Right Split and a Floating Window (`<A-z>`).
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
  vim.notify("OpenCode: switched layout to `" .. next_layout .. "`", vim.log.levels.INFO)
end

--- Custom Sidekick `cli.context` resolvers so ALL `<leader>ap` prompts understand
--- `gitreview://` Commit-Stride buffers and `{hunk}` (`mini.diff` unified hunk under cursor).
---@return table<string, fun(ctx: table): any>
function M.context_resolvers()
  local function format_review_buf(ctx, include_pos)
    local buf = ctx.buf
    if not buf or not vim.api.nvim_buf_is_valid(buf) or not vim.b[buf].git_review_relpath then
      return nil
    end
    local rel = vim.b[buf].git_review_relpath
    local commit = vim.b[buf].git_review_commit
    if not include_pos then
      return commit and string.format("@%s (commit %s)", rel, commit) or ("@" .. rel)
    end
    local l1, l2 = ctx.row or 1, ctx.row or 1
    if ctx.range and ctx.range.from and ctx.range.to then
      l1 = math.min(ctx.range.from[1], ctx.range.to[1])
      l2 = math.max(ctx.range.from[1], ctx.range.to[1])
    end
    local range = (l1 == l2) and (":L" .. l1) or string.format(":L%d-L%d", l1, l2)
    return commit and string.format("@%s %s (commit %s)", rel, range, commit) or string.format("@%s %s", rel, range)
  end

  return {
    position = function(ctx)
      local custom = format_review_buf(ctx, true)
      if custom then
        return custom
      end
      local Loc = require("sidekick.cli.context.location")
      return Loc.is_file(ctx.buf) and Loc.get(ctx, { kind = "position" }) or false
    end,
    file = function(ctx)
      local custom = format_review_buf(ctx, false)
      if custom then
        return custom
      end
      local Loc = require("sidekick.cli.context.location")
      return Loc.is_file(ctx.buf) and Loc.get(ctx, { kind = "file" }) or false
    end,
    hunk = function(ctx)
      local buf = ctx.buf
      if not buf or not vim.api.nvim_buf_is_valid(buf) then
        return false
      end
      local ok_d, diff = pcall(require, "mini.diff")
      local data = ok_d and diff.get_buf_data(buf) or nil
      if not data or not data.ref_text or not data.hunks or #data.hunks == 0 then
        return false
      end
      local row = ctx.row or 1
      local target_hunk
      for _, h in ipairs(data.hunks) do
        local h_start = math.max(1, h.buf_start)
        local h_end = math.max(h_start, h.buf_start + math.max(1, h.buf_count) - 1)
        if row >= h_start - 1 and row <= h_end + 1 then
          target_hunk = h
          break
        end
      end
      if not target_hunk then
        return false
      end
      local ref_lines = vim.split(data.ref_text, "\n", { plain = true })
      local buf_lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      local ok_gr, gr = pcall(require, "utils.git_review")
      local h_start = math.max(1, target_hunk.buf_start)
      local h_end = math.max(h_start, target_hunk.buf_start + math.max(1, target_hunk.buf_count) - 1)
      local loc = (ok_gr and gr.format_location(buf, h_start, h_end))
        or to_rel_mention(vim.api.nvim_buf_get_name(buf), ctx.cwd)
        or "current buffer"
      local out = { loc, "```diff" }
      if target_hunk.ref_count > 0 then
        for r = target_hunk.ref_start, math.min(#ref_lines, target_hunk.ref_start + target_hunk.ref_count - 1) do
          table.insert(out, "- " .. (ref_lines[r] or ""))
        end
      end
      if target_hunk.buf_count > 0 then
        for b = target_hunk.buf_start, math.min(#buf_lines, target_hunk.buf_start + target_hunk.buf_count - 1) do
          table.insert(out, "+ " .. (buf_lines[b] or ""))
        end
      end
      table.insert(out, "```")
      return out
    end,
  }
end

--- Extend Sidekick's `Loc.is_file` so built-in `{this}` triggers `{position}` on `gitreview://` buffers.
function M.patch_sidekick_location()
  local ok, Loc = pcall(require, "sidekick.cli.context.location")
  if not ok or Loc._home_patched then
    return
  end
  local orig_is_file = Loc.is_file
  Loc.is_file = function(buf)
    if buf and vim.api.nvim_buf_is_valid(buf) and vim.b[buf].git_review_relpath ~= nil then
      return true
    end
    return orig_is_file(buf)
  end
  Loc._home_patched = true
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

--- Send the current Quickfix entry (`all = false`) or all entries (`all = true`) to OpenCode
--- and automatically save an invisible Git AI checkpoint (`<leader>gA`).
---@param all? boolean
function M.send_qf(all)
  local qf = vim.fn.getqflist({ items = 1, idx = 0, title = 1 })
  local items = qf.items or {}
  if #items == 0 then
    vim.notify("OpenCode: Quickfix list is empty", vim.log.levels.WARN)
    return
  end

  local ok_gr, git_review = pcall(require, "utils.git_review")
  local cwd = (ok_gr and git_review.git_root()) or workspace_root()
  if ok_gr then
    git_review.save_checkpoint("before QF fix", true)
  end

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

-- ─── Live-History Neovim Markdown Compose Split (`<C-g>`) ────────────────────

--- Open a 12-line Markdown compose split on the left while keeping OpenCode's live
--- conversation history 100% visible on the right (`<C-g>` inside Sidekick or `:AiCompose`).
function M.compose_prompt()
  vim.cmd.stopinsert()

  if M._compose and M._compose.win and vim.api.nvim_win_is_valid(M._compose.win) then
    vim.api.nvim_set_current_win(M._compose.win)
    vim.schedule(function()
      vim.cmd.startinsert()
    end)
    return
  end

  local sidekick_win = find_sidekick_win()
  local editor_win = find_editor_win()
  vim.api.nvim_set_current_win(editor_win)
  vim.cmd("noswapfile botright 12new")

  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_get_current_buf()
  local group = vim.api.nvim_create_augroup("ai_live_compose_" .. buf, { clear = true })

  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].filetype = "markdown"
  vim.wo[win].wrap = true
  vim.wo[win].winbar =
    "%#DiagnosticInfo# 󰚩 Compose → OpenCode %* %#Comment#(<C-s> / q paste • <A-CR> submit • <A-f>/<A-b> @file • <C-l> OpenCode • ZQ cancel)%*"

  M._compose = { buf = buf, win = win, sidekick_win = sidekick_win, group = group }

  local closed = false
  local function cleanup()
    if closed then
      return false
    end
    closed = true
    M._compose = nil
    pcall(vim.api.nvim_del_augroup_by_id, group)
    return true
  end

  local function read_body()
    if not vim.api.nvim_buf_is_valid(buf) then
      return ""
    end
    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    return vim.trim(table.concat(lines, "\n"))
  end

  local function apply_and_close(submit, refocus)
    if not cleanup() then
      return
    end
    local body = read_body()
    if vim.api.nvim_win_is_valid(win) and #vim.api.nvim_tabpage_list_wins(0) > 1 then
      pcall(vim.api.nvim_win_close, win, true)
    end
    if body ~= "" then
      M.send_command(body, { submit = submit == true, focus = refocus ~= false })
    elseif refocus ~= false then
      vim.schedule(function()
        refocus_sidekick(sidekick_win)
      end)
    end
  end

  local function cancel_and_close()
    if not cleanup() then
      return
    end
    if vim.api.nvim_win_is_valid(win) and #vim.api.nvim_tabpage_list_wins(0) > 1 then
      pcall(vim.api.nvim_win_close, win, true)
    end
    vim.schedule(function()
      refocus_sidekick(sidekick_win)
    end)
  end

  local function insert_mention(kind)
    local was_insert = vim.api.nvim_get_mode().mode:sub(1, 1) == "i"
    vim.cmd.stopinsert()
    M.pick_mentions(kind, function(text)
      if vim.api.nvim_win_is_valid(win) and vim.api.nvim_buf_is_valid(buf) then
        vim.api.nvim_set_current_win(win)
        vim.api.nvim_put({ text }, "c", true, true)
        if was_insert then
          vim.cmd.startinsert()
        end
      end
    end, {
      on_cancel = function()
        if vim.api.nvim_win_is_valid(win) then
          vim.api.nvim_set_current_win(win)
          if was_insert then
            vim.cmd.startinsert()
          end
        end
      end,
    })
  end

  vim.keymap.set({ "n", "i" }, "<A-f>", function()
    insert_mention("files")
  end, { buffer = buf, silent = true, desc = "Insert @file via MiniPick" })
  vim.keymap.set({ "n", "i" }, "<A-b>", function()
    insert_mention("buffers")
  end, { buffer = buf, silent = true, desc = "Insert @buffer via MiniPick" })

  vim.keymap.set({ "n", "i", "x" }, "<C-s>", function()
    vim.cmd.stopinsert()
    apply_and_close(false, true)
  end, { buffer = buf, silent = true, desc = "Paste prompt into OpenCode" })

  vim.keymap.set({ "n", "i", "x" }, "<A-CR>", function()
    vim.cmd.stopinsert()
    apply_and_close(true, true)
  end, { buffer = buf, silent = true, desc = "Paste and submit prompt to OpenCode" })

  vim.keymap.set("n", "q", function()
    apply_and_close(false, true)
  end, { buffer = buf, silent = true, desc = "Paste prompt into OpenCode" })

  vim.keymap.set("n", "<C-c>", cancel_and_close, { buffer = buf, silent = true, desc = "Cancel compose" })
  vim.keymap.set("n", "ZQ", cancel_and_close, { buffer = buf, silent = true, desc = "Cancel compose" })

  vim.api.nvim_create_autocmd({ "BufWipeout", "BufUnload" }, {
    group = group,
    buffer = buf,
    callback = function()
      cleanup()
    end,
  })

  vim.api.nvim_create_autocmd("WinEnter", {
    group = group,
    callback = function()
      local cur_win = vim.api.nvim_get_current_win()
      local cur_buf = vim.api.nvim_win_get_buf(cur_win)
      if vim.bo[cur_buf].filetype == "sidekick_terminal" or vim.w[cur_win].sidekick_cli ~= nil then
        apply_and_close(false, false)
        vim.schedule(function()
          vim.cmd.startinsert()
        end)
      end
    end,
  })

  vim.schedule(function()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_set_current_win(win)
      vim.cmd.startinsert()
    end
  end)
end

-- ─── Terminal File Jumping & Buffer Keymaps ──────────────────────────────────

--- Jump from a `file:///path#L10` or `@path/to/file:10` reference under the cursor in
--- the Sidekick terminal buffer directly into the main editor window.
function M.goto_file_from_terminal()
  local line_str = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1

  local function open_in_editor(filepath, lnum)
    local win = find_editor_win()
    vim.api.nvim_set_current_win(win)
    pcall(vim.cmd, "edit " .. vim.fn.fnameescape(filepath))
    if lnum and lnum > 0 then
      pcall(vim.api.nvim_win_set_cursor, win, { lnum, 0 })
      vim.cmd("normal! zz")
    end
    vim.cmd.stopinsert()
  end

  for s, url, e in line_str:gmatch("()file://([^%s%)%]\"'<>]+)()") do
    if col >= s and col <= e then
      local p, lnum = url:match("^([^#]+)#L(%d+)")
      if vim.fn.filereadable(p or url) == 1 then
        return open_in_editor(p or url, tonumber(lnum) or 0)
      end
    end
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

--- Configure buffer-local enhancements on every Sidekick terminal buffer.
---@param buf integer
function M.setup_terminal_buffer(buf)
  vim.keymap.set(
    "t",
    "<c-g>",
    M.compose_prompt,
    { buffer = buf, silent = true, desc = "OpenCode: Compose prompt in Neovim (keeps chat visible)" }
  )
  vim.keymap.set(
    { "t", "n" },
    "<a-z>",
    M.toggle_layout,
    { buffer = buf, silent = true, desc = "OpenCode: Toggle Split / Float layout" }
  )
  vim.keymap.set(
    { "t", "n" },
    "<a-w>",
    M.cycle_width,
    { buffer = buf, silent = true, desc = "OpenCode: Cycle Split Width (35% / 45% / 62%)" }
  )
  vim.keymap.set(
    "n",
    "gf",
    M.goto_file_from_terminal,
    { buffer = buf, silent = true, desc = "OpenCode: Open file under cursor in editor" }
  )
  vim.keymap.set(
    "n",
    "gF",
    M.goto_file_from_terminal,
    { buffer = buf, silent = true, desc = "OpenCode: Open file+line under cursor in editor" }
  )
end

function M.setup()
  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("opencode_sidekick_integration", { clear = true }),
    pattern = "sidekick_terminal",
    callback = function(ev)
      M.setup_terminal_buffer(ev.buf)
    end,
  })

  vim.api.nvim_create_user_command("AiCompose", function()
    M.compose_prompt()
  end, { desc = "Open live-history Neovim Markdown compose split for OpenCode" })

  vim.api.nvim_create_user_command("AiContinue", function()
    M.continue_session()
  end, { desc = "Launch or focus Sidekick with `opencode --continue`" })
end

return M
