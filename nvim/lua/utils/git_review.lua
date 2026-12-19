local M = {}

local api = vim.api
local ns_deleted = api.nvim_create_namespace("git_review_deleted")
local ns_notes = api.nvim_create_namespace("git_review_notes")
local ns_pick = api.nvim_create_namespace("git_review_pick_hl")

---@class GitReviewFile
---@field status string One of "M", "A", "D", "R", "C", "?"
---@field path string Target (new) relative path
---@field old_path? string Original relative path when renamed/copied
---@field added integer
---@field deleted integer
---@field binary? boolean

---@class GitReviewCommit
---@field hash string
---@field short string
---@field subject string

---@class GitReviewNote
---@field id integer
---@field cwd string
---@field relpath string
---@field l1 integer
---@field l2 integer
---@field commit? string
---@field note string
---@field snippet? string[]

---@class GitReviewState
---@field mode "working"|"base"|"commit"|"range"|"checkpoint"
---@field cwd string
---@field win integer
---@field orig_winbar string
---@field base_rev string
---@field target_rev? string
---@field label string
---@field files GitReviewFile[]
---@field file_idx integer
---@field commits? GitReviewCommit[]
---@field commit_idx? integer
---@field range_label? string
---@field scratch_bufs integer[]
---@field pinned_bufs table<integer, boolean>
---@field active_buf? integer
---@field saved_keymaps? table[]

---@type GitReviewState?
M._state = nil

---@type GitReviewNote[]
M._notes = {}
M._next_note_id = 0

---@type table<string, { sha: string, label: string, time: string }>
M._checkpoints = {}

-- ─── Git Subprocess Helpers ──────────────────────────────────────────────────

local function git_lines(args, cwd)
  local cmd = { "git", "--no-pager", "-c", "core.quotepath=false" }
  if cwd and cwd ~= "" then
    vim.list_extend(cmd, { "-C", cwd })
  end
  vim.list_extend(cmd, args)
  local out = vim.system(cmd, { text = true }):wait()
  if out.code ~= 0 then
    return nil, vim.trim(out.stderr or out.stdout or "")
  end
  return vim.split(out.stdout or "", "\n", { trimempty = true }), nil
end

local function git_raw_lines(args, cwd)
  local cmd = { "git", "--no-pager", "-c", "core.quotepath=false", "-C", cwd }
  vim.list_extend(cmd, args)
  local out = vim.system(cmd, { text = true }):wait()
  if out.code ~= 0 then
    return nil
  end
  local text = out.stdout or ""
  if text == "" then
    return {}
  end
  text = text:gsub("\r\n", "\n"):gsub("\n$", "")
  return vim.split(text, "\n", { plain = true })
end

--- Resolve the Git worktree root for the active session or current buffer.
---@return string
function M.git_root()
  if M._state and M._state.cwd and M._state.cwd ~= "" then
    return M._state.cwd
  end
  local buf_path = api.nvim_buf_get_name(0)
  if buf_path ~= "" and not buf_path:match("^%w+://") then
    local root = (git_lines({ "rev-parse", "--show-toplevel" }, vim.fs.dirname(buf_path)) or {})[1]
    if root and root ~= "" then
      return root
    end
  end
  return (git_lines({ "rev-parse", "--show-toplevel" }, vim.fn.getcwd()) or {})[1]
    or vim.fs.root(0, { ".git" })
    or vim.fn.getcwd()
end

local function rev_exists(rev, cwd)
  local lines = git_lines({ "rev-parse", "--verify", "--quiet", rev .. "^{commit}" }, cwd)
  return lines ~= nil and #lines > 0
end

local function parent_or_empty_tree(commit, cwd)
  if rev_exists(commit .. "^", cwd) then
    return commit .. "^"
  end
  return "4b825dc642cb6eb9a060e54bf8d69288fbee4904"
end

--- Resolve best remote/base ref to compare `HEAD` against (`@{upstream}`, `origin/HEAD`, `main`, etc.).
---@param cwd? string
---@return string
function M.resolve_base_ref(cwd)
  cwd = cwd or M.git_root()
  local head_sha = (git_lines({ "rev-parse", "--verify", "--quiet", "HEAD" }, cwd) or {})[1]
  local upstream = (git_lines({ "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{upstream}" }, cwd) or {})[1]

  local candidates = {}
  if upstream and upstream ~= "" then
    table.insert(candidates, upstream)
  end
  vim.list_extend(candidates, {
    "origin/HEAD",
    "origin/main",
    "origin/master",
    "main",
    "master",
  })

  for _, cand in ipairs(candidates) do
    local sha = (git_lines({ "rev-parse", "--verify", "--quiet", cand .. "^{commit}" }, cwd) or {})[1]
    if sha and sha ~= head_sha then
      return cand
    end
  end
  for _, cand in ipairs(candidates) do
    if rev_exists(cand, cwd) then
      return cand
    end
  end
  return rev_exists("HEAD~1", cwd) and "HEAD~1" or "HEAD"
end

local function collect_changed_files(cwd, base_rev, target_rev)
  local range_args = target_rev and { base_rev, target_rev } or { base_rev }
  local status_cmd = vim.list_extend(
    { "git", "--no-pager", "-c", "core.quotepath=false", "-C", cwd, "diff", "--name-status", "-M", "-z" },
    range_args
  )
  local st_out = vim.system(status_cmd, { text = true }):wait()

  local files, by_path = {}, {}
  if st_out.code == 0 and st_out.stdout and st_out.stdout ~= "" then
    local tokens = vim.split(st_out.stdout, "\0", { plain = true })
    local i = 1
    while i <= #tokens do
      local code = tokens[i]
      if not code or code == "" then
        break
      end
      local kind = code:sub(1, 1)
      if kind == "R" or kind == "C" then
        local old_p, new_p = tokens[i + 1], tokens[i + 2]
        i = i + 3
        if new_p and new_p ~= "" then
          local entry = { status = kind, path = new_p, old_path = old_p, added = 0, deleted = 0 }
          table.insert(files, entry)
          by_path[new_p] = entry
        end
      else
        local p = tokens[i + 1]
        i = i + 2
        if p and p ~= "" then
          local entry = { status = kind, path = p, added = 0, deleted = 0 }
          table.insert(files, entry)
          by_path[p] = entry
        end
      end
    end
  end

  local num_cmd = vim.list_extend(
    { "git", "--no-pager", "-c", "core.quotepath=false", "-C", cwd, "diff", "--numstat", "-M", "-z" },
    range_args
  )
  local num_out = vim.system(num_cmd, { text = true }):wait()
  if num_out.code == 0 and num_out.stdout and num_out.stdout ~= "" then
    local tokens = vim.split(num_out.stdout, "\0", { plain = true })
    local i = 1
    while i <= #tokens do
      local tok = tokens[i]
      if not tok or tok == "" then
        break
      end
      local add_s, del_s, rest = tok:match("^([^\t]+)\t([^\t]+)\t(.*)$")
      if add_s and del_s then
        local p = rest
        if rest == "" then
          p = tokens[i + 2]
          i = i + 3
        else
          i = i + 1
        end
        local entry = p and by_path[p]
        if entry then
          if add_s == "-" or del_s == "-" then
            entry.binary = true
          else
            entry.added = tonumber(add_s) or 0
            entry.deleted = tonumber(del_s) or 0
          end
        end
      else
        i = i + 1
      end
    end
  end

  if not target_rev then
    local untracked = git_lines({ "ls-files", "--others", "--exclude-standard" }, cwd) or {}
    for _, p in ipairs(untracked) do
      if not by_path[p] then
        local full = cwd .. "/" .. p
        local line_count = 0
        if vim.fn.filereadable(full) == 1 then
          local ok_r, l = pcall(vim.fn.readfile, full)
          line_count = ok_r and #l or 0
        end
        local entry = { status = "?", path = p, added = line_count, deleted = 0 }
        table.insert(files, entry)
        by_path[p] = entry
      end
    end
  end

  return files
end

local function collect_commits(range_arg, cwd, max_count)
  local args = { "log", "--reverse", "--format=%H\x1f%h\x1f%s" }
  if max_count then
    vim.list_extend(args, { "-n", tostring(max_count) })
  end
  if range_arg ~= "" then
    table.insert(args, range_arg)
  end
  local lines = git_lines(args, cwd) or {}
  local items = {}
  for _, line in ipairs(lines) do
    local parts = vim.split(line, "\x1f", { plain = true })
    if parts[1] and parts[1] ~= "" then
      table.insert(items, {
        hash = parts[1],
        short = parts[2] or parts[1]:sub(1, 7),
        subject = parts[3] or "",
      })
    end
  end
  return items
end

-- ─── MiniDiff Public API Helpers ─────────────────────────────────────────────

local function ensure_minidiff()
  local ok, diff = pcall(require, "mini.diff")
  return ok and diff or nil
end

local function apply_minidiff_overlay(buf, base_lines, on_ready)
  local diff = ensure_minidiff()
  if not diff or not api.nvim_buf_is_valid(buf) then
    return
  end

  vim.b[buf].minidiff_config = { source = diff.gen_source.none() }
  pcall(diff.disable, buf)
  pcall(diff.enable, buf)
  diff.set_ref_text(buf, base_lines)

  vim.defer_fn(function()
    if not api.nvim_buf_is_valid(buf) then
      return
    end
    local data = diff.get_buf_data(buf)
    if data and not data.overlay then
      pcall(diff.toggle_overlay, buf)
    end
    if on_ready then
      on_ready(diff.get_buf_data(buf))
    end
  end, 35)
end

local function restore_minidiff_default(buf)
  local diff = ensure_minidiff()
  if not diff or not api.nvim_buf_is_valid(buf) then
    return
  end
  local data = diff.get_buf_data(buf)
  if data and data.overlay then
    pcall(diff.toggle_overlay, buf)
  end
  vim.b[buf].minidiff_config = nil
  pcall(diff.disable, buf)
  if vim.bo[buf].buftype == "" and api.nvim_buf_get_name(buf) ~= "" then
    pcall(diff.enable, buf)
  end
end

-- ─── Buffer Keymap & Scratch Buffer Management ───────────────────────────────

local function clear_buf_keymaps(st)
  local buf = st.active_buf
  if buf and api.nvim_buf_is_valid(buf) and st.saved_keymaps then
    for _, rec in ipairs(st.saved_keymaps) do
      pcall(vim.keymap.del, rec.mode, rec.lhs, { buffer = buf })
      if rec.prev and rec.prev.lhs and rec.prev.buffer == 1 then
        pcall(vim.fn.mapset, rec.mode, false, rec.prev)
      end
    end
  end
  st.active_buf = nil
  st.saved_keymaps = nil
end

local function set_review_map(st, buf, mode, lhs, rhs, desc)
  st.saved_keymaps = st.saved_keymaps or {}
  local prev = api.nvim_buf_call(buf, function()
    return vim.fn.maparg(lhs, mode, false, true)
  end)
  table.insert(st.saved_keymaps, { mode = mode, lhs = lhs, prev = prev })
  vim.keymap.set(mode, lhs, rhs, { buffer = buf, silent = true, nowait = true, desc = desc })
end

local function make_scratch_buf(st, lines, name, match_path)
  if name and vim.fn.bufexists(name) == 1 then
    local existing = vim.fn.bufnr(name)
    if api.nvim_buf_is_valid(existing) then
      pcall(api.nvim_buf_delete, existing, { force = true })
    end
  end
  local buf = api.nvim_create_buf(false, true)
  if name then
    pcall(api.nvim_buf_set_name, buf, name)
  end
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].modifiable = true
  api.nvim_buf_set_lines(buf, 0, -1, false, #lines > 0 and lines or { "" })
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
  if match_path then
    local ft = vim.filetype.match({ filename = match_path, buf = buf })
    if ft and ft ~= "" then
      vim.bo[buf].filetype = ft
    end
  end
  table.insert(st.scratch_bufs, buf)
  return buf
end

local function wipe_scratch_bufs(st, keep_buf)
  local kept = {}
  for _, b in ipairs(st.scratch_bufs or {}) do
    if b == keep_buf then
      table.insert(kept, b)
    elseif api.nvim_buf_is_valid(b) and #vim.fn.win_findbuf(b) == 0 then
      pcall(api.nvim_buf_delete, b, { force = true })
    end
  end
  st.scratch_bufs = kept
end

local function restore_all_pinned(st, keep_buf)
  for buf in pairs(st.pinned_bufs or {}) do
    if buf ~= keep_buf then
      restore_minidiff_default(buf)
      st.pinned_bufs[buf] = nil
    end
  end
end

-- ─── Buffer Path & Line-Range Resolution ─────────────────────────────────────

function M.resolve_buf_path(buf)
  if vim.b[buf].git_review_relpath then
    return vim.b[buf].git_review_relpath, vim.b[buf].git_review_cwd or M.git_root(), vim.b[buf].git_review_commit
  end

  local name = api.nvim_buf_get_name(buf)
  if not name or name == "" then
    return nil, nil, nil
  end

  local rev, rel = name:match("^gitreview://([^:]+):(.+)$")
  if rev and rel then
    return rel, M.git_root(), rev
  end

  local cwd = M.git_root()
  local ok_rel, r = pcall(vim.fs.relpath, cwd, name)
  if ok_rel and r and r ~= "" and r ~= "." then
    return r, cwd, nil
  end
  local cwd0 = vim.fn.getcwd(0)
  local ok0, r0 = pcall(vim.fs.relpath, cwd0, name)
  if ok0 and r0 and r0 ~= "" and r0 ~= "." then
    return r0, cwd0, nil
  end
  return name, cwd, nil
end

local function current_line_range()
  local mode = vim.fn.mode()
  if mode:find("[vV\22]") then
    local l1 = vim.fn.line("v")
    local l2 = vim.fn.line(".")
    api.nvim_feedkeys(api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
    return (l1 <= l2) and l1 or l2, (l1 <= l2) and l2 or l1
  end
  local cur = api.nvim_win_get_cursor(0)[1]
  return cur, cur
end

function M.format_location(buf, l1, l2)
  local rel, _, commit_tag = M.resolve_buf_path(buf)
  if not rel then
    return nil
  end
  local range = (l1 == l2) and (":L" .. l1) or string.format(":L%d-L%d", l1, l2)
  if commit_tag then
    return string.format("@%s %s (commit %s)", rel, range, commit_tag)
  end
  return string.format("@%s %s", rel, range)
end

-- ─── Inline PR-Style Review Draft Basket ─────────────────────────────────────

local function render_notes_for_buf(buf)
  if not api.nvim_buf_is_valid(buf) then
    return
  end
  api.nvim_buf_clear_namespace(buf, ns_notes, 0, -1)
  if #M._notes == 0 then
    return
  end

  local rel, _, commit_tag = M.resolve_buf_path(buf)
  if not rel then
    return
  end
  local line_count = api.nvim_buf_line_count(buf)
  if line_count == 0 then
    return
  end

  for _, n in ipairs(M._notes) do
    if n.relpath == rel and (n.commit == commit_tag or (not n.commit and not commit_tag)) then
      local anchor = math.max(1, math.min(n.l2, line_count)) - 1
      local range_str = (n.l1 == n.l2) and ("L" .. n.l1) or string.format("L%d-%d", n.l1, n.l2)
      api.nvim_buf_set_extmark(buf, ns_notes, anchor, 0, {
        sign_text = "󰍨",
        sign_hl_group = "DiagnosticInfo",
        priority = 250,
        virt_lines = {
          {
            { string.format("  󰍨 [Draft #%d %s] ", n.id, range_str), "DiagnosticInfo" },
            { n.note, "Comment" },
          },
        },
      })
    end
  end
end

local function refresh_all_note_marks()
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) then
      render_notes_for_buf(buf)
    end
  end
end

local function capture_hunk_snippet(buf, l1, l2)
  local diff = ensure_minidiff()
  if not diff then
    return nil
  end
  local data = diff.get_buf_data(buf)
  if not data or not data.ref_text or not data.hunks or #data.hunks == 0 then
    return nil
  end
  local ref_lines = vim.split(data.ref_text, "\n", { plain = true })
  local buf_lines = api.nvim_buf_get_lines(buf, 0, -1, false)

  local out = {}
  for _, h in ipairs(data.hunks) do
    local h_start = math.max(1, h.buf_start)
    local h_end = math.max(h_start, h.buf_start + math.max(1, h.buf_count) - 1)
    if h_end >= (l1 - 2) and h_start <= (l2 + 2) then
      if h.ref_count > 0 then
        for r = h.ref_start, math.min(#ref_lines, h.ref_start + h.ref_count - 1) do
          table.insert(out, "- " .. (ref_lines[r] or ""))
        end
      end
      if h.buf_count > 0 then
        for b = h.buf_start, math.min(#buf_lines, h.buf_start + h.buf_count - 1) do
          table.insert(out, "+ " .. (buf_lines[b] or ""))
        end
      end
      if #out >= 24 then
        break
      end
    end
  end
  return #out > 0 and out or nil
end

local update_winbar

--- `<leader>ac`: drop an inline PR-style draft review note on the current line/selection
--- without shifting focus away from your diff. Flush all drafts to OpenCode with `<leader>aS`.
function M.add_note()
  local buf = api.nvim_get_current_buf()
  local l1, l2 = current_line_range()
  local rel, cwd, commit_tag = M.resolve_buf_path(buf)
  local ref = M.format_location(buf, l1, l2)
  if not rel or not ref then
    vim.notify("GitReview: cannot resolve file location for current buffer", vim.log.levels.WARN)
    return
  end

  local snippet = capture_hunk_snippet(buf, l1, l2)

  vim.ui.input({ prompt = string.format("Draft review note (%s): ", ref) }, function(input)
    local note = vim.trim(input or "")
    if note == "" then
      return
    end
    M._next_note_id = M._next_note_id + 1
    table.insert(M._notes, {
      id = M._next_note_id,
      cwd = cwd or M.git_root(),
      relpath = rel,
      l1 = l1,
      l2 = l2,
      commit = commit_tag,
      note = note,
      snippet = snippet,
    })
    render_notes_for_buf(buf)
    if M._state then
      update_winbar(M._state)
    end
    vim.notify(
      string.format("Saved draft #%d (%d pending — <leader>aS to send batch to OpenCode)", M._next_note_id, #M._notes),
      vim.log.levels.INFO
    )
  end)
end

--- `<leader>aN`: browse, jump to, edit, delete, or flush pending inline review draft notes via `MiniPick`.
function M.manage_notes()
  if #M._notes == 0 then
    vim.notify("GitReview: no pending review notes (press <leader>ac on any line to add one)", vim.log.levels.INFO)
    return
  end

  local MiniPick = require("mini.pick")
  local items = {}
  for idx, n in ipairs(M._notes) do
    local range_str = (n.l1 == n.l2) and (":L" .. n.l1) or string.format(":L%d-L%d", n.l1, n.l2)
    local ctag = n.commit and (" (" .. n.commit .. ")") or ""
    table.insert(items, {
      idx = idx,
      note_entry = n,
      text = string.format("#%d %s %s%s — %s", n.id, n.relpath, range_str, ctag, n.note),
    })
  end

  local function current_entry()
    local m = MiniPick.get_picker_matches()
    return m and m.current and m.current.note_entry or nil
  end

  MiniPick.start({
    source = {
      name = string.format("󰍨 Review Draft Notes [%d] (<CR> jump • <C-e> edit • <C-d> del • <C-s> flush)", #items),
      items = items,
      preview = function(buf_id, item)
        local n = item.note_entry
        local range_str = (n.l1 == n.l2) and (":L" .. n.l1) or string.format(":L%d-L%d", n.l1, n.l2)
        local lines = {
          string.format("# Draft #%d — @%s %s", n.id, n.relpath, range_str),
          n.commit and ("Commit: `" .. n.commit .. "`") or "Target: working tree",
          "",
          n.note,
        }
        if n.snippet and #n.snippet > 0 then
          table.insert(lines, "")
          table.insert(lines, "```diff")
          vim.list_extend(lines, n.snippet)
          table.insert(lines, "```")
        end
        vim.bo[buf_id].filetype = "markdown"
        api.nvim_buf_set_lines(buf_id, 0, -1, false, lines)
      end,
      choose = function(item)
        if not item then
          return
        end
        local n = item.note_entry
        vim.schedule(function()
          local win = (M._state and api.nvim_win_is_valid(M._state.win)) and M._state.win
            or require("utils.ai").find_editor_win()
          api.nvim_set_current_win(win)
          local full = n.cwd .. "/" .. n.relpath
          if vim.fn.filereadable(full) == 1 then
            vim.cmd("edit " .. vim.fn.fnameescape(full))
            pcall(api.nvim_win_set_cursor, win, { n.l1, 0 })
            vim.cmd("normal! zz")
          end
        end)
      end,
    },
    mappings = {
      choose_in_split = "",
      choose_in_vsplit = "",
      edit_note = {
        char = "<C-e>",
        func = function()
          local n = current_entry()
          if not n then
            return false
          end
          vim.schedule(function()
            vim.ui.input({ prompt = string.format("Edit draft #%d: ", n.id), default = n.note }, function(input)
              local updated = vim.trim(input or "")
              if updated ~= "" then
                n.note = updated
                refresh_all_note_marks()
                vim.notify("Updated draft #" .. n.id, vim.log.levels.INFO)
              end
            end)
          end)
          return true
        end,
      },
      delete_note = {
        char = "<C-d>",
        func = function()
          local n = current_entry()
          if not n then
            return false
          end
          M._notes = vim.tbl_filter(function(x)
            return x.id ~= n.id
          end, M._notes)
          refresh_all_note_marks()
          if M._state then
            update_winbar(M._state)
          end
          vim.schedule(function()
            vim.notify("Deleted draft #" .. n.id, vim.log.levels.INFO)
            if #M._notes > 0 then
              M.manage_notes()
            end
          end)
          return true
        end,
      },
      flush_all = {
        char = "<C-s>",
        func = function()
          vim.schedule(function()
            M.flush_notes()
          end)
          return true
        end,
      },
      clear_all = {
        char = "<M-d>",
        func = function()
          M._notes = {}
          refresh_all_note_marks()
          if M._state then
            update_winbar(M._state)
          end
          vim.notify("Cleared all pending review draft notes", vim.log.levels.INFO)
          return true
        end,
      },
    },
  })
end

--- `<leader>aS`: flush all pending inline draft notes as one structured, file-grouped review prompt
--- into OpenCode (and auto-save an invisible `git stash create` checkpoint for `<leader>gA`).
---@param opts? { submit?: boolean }
function M.flush_notes(opts)
  opts = opts or {}
  if #M._notes == 0 then
    vim.notify("GitReview: no pending review notes to send (press <leader>ac to add notes)", vim.log.levels.WARN)
    return
  end

  M.save_checkpoint("before review batch", true)

  local file_order = {}
  local by_file = {}
  for _, n in ipairs(M._notes) do
    if not by_file[n.relpath] then
      by_file[n.relpath] = {}
      table.insert(file_order, n.relpath)
    end
    table.insert(by_file[n.relpath], n)
  end

  local lines = {
    string.format("Please address these %d code review comment(s):", #M._notes),
    "",
  }

  for _, rel in ipairs(file_order) do
    local group = by_file[rel]
    table.sort(group, function(a, b)
      return a.l1 < b.l1
    end)
    table.insert(lines, "### @" .. rel)
    for _, n in ipairs(group) do
      local range_str = (n.l1 == n.l2) and (":L" .. n.l1) or string.format(":L%d-L%d", n.l1, n.l2)
      local ctag = n.commit and string.format(" (commit %s)", n.commit) or ""
      table.insert(lines, string.format("- @%s %s%s: %s", rel, range_str, ctag, n.note))
      if n.snippet and #n.snippet > 0 then
        table.insert(lines, "  ```diff")
        for _, sl in ipairs(n.snippet) do
          table.insert(lines, "  " .. sl)
        end
        table.insert(lines, "  ```")
      end
    end
    table.insert(lines, "")
  end

  local count = #M._notes
  M._notes = {}
  refresh_all_note_marks()
  if M._state then
    update_winbar(M._state)
  end

  require("utils.ai").send_command(table.concat(lines, "\n"), {
    submit = opts.submit == true,
    focus = true,
  })
  vim.notify(
    string.format("Flushed %d review note(s) → OpenCode (AI checkpoint saved — <leader>gA to diff turn)", count),
    vim.log.levels.INFO
  )
end

--- `<leader>at`: instant 1-off send of clean `@rel/path :Lstart-Lend ` into OpenCode and focus prompt.
function M.send_location_to_ai()
  local buf = api.nvim_get_current_buf()
  local l1, l2 = current_line_range()
  local ref = M.format_location(buf, l1, l2)
  if not ref then
    require("sidekick.cli").send({ name = "opencode", msg = "{this}", submit = false, focus = true })
    return
  end
  require("utils.ai").send_command(ref .. " ", { submit = false, focus = true })
end

-- ─── Invisible `git stash create` AI Turn Checkpoint ─────────────────────────

--- Snapshot the current working-tree state via `git stash create` (zero mutation to tree or stash list).
---@param label? string
---@param silent? boolean
---@return string? sha
function M.save_checkpoint(label, silent)
  local cwd = M.git_root()
  if not rev_exists("HEAD", cwd) then
    return nil
  end
  local sha = (git_lines({ "stash", "create" }, cwd) or {})[1]
  if not sha or sha == "" then
    sha = (git_lines({ "rev-parse", "HEAD" }, cwd) or {})[1]
  end
  if not sha or sha == "" then
    return nil
  end
  local cp = {
    sha = sha,
    label = label or "AI checkpoint",
    time = os.date("%H:%M:%S"),
  }
  M._checkpoints[cwd] = cp
  if not silent then
    vim.notify(
      string.format("GitReview: saved AI checkpoint %s (%s) — press <leader>gA after edits", sha:sub(1, 8), cp.time),
      vim.log.levels.INFO
    )
  end
  return sha
end

-- ─── 1-Tab Inline Review UI & Navigation ─────────────────────────────────────

function M.is_active()
  return M._state ~= nil and api.nvim_win_is_valid(M._state.win)
end

update_winbar = function(st)
  if not api.nvim_win_is_valid(st.win) then
    return
  end
  local f = st.files[st.file_idx]
  if not f then
    return
  end
  local stat_str = f.binary and "Bin" or string.format("+%d -%d", f.added, f.deleted)
  local status_tag = f.status == "D" and " [DELETED]" or (f.status == "A" or f.status == "?") and " [ADDED]" or ""
  local commit_prefix = ""
  if st.commits and st.commit_idx and st.commits[st.commit_idx] then
    local c = st.commits[st.commit_idx]
    commit_prefix = string.format("[%d/%d] %s • ", st.commit_idx, #st.commits, c.short)
  elseif st.label ~= "" then
    commit_prefix = st.label .. " • "
  end
  local name_display = f.old_path and (vim.fs.basename(f.old_path) .. " → " .. f.path) or f.path
  name_display = name_display:gsub("%%", "%%%%")
  commit_prefix = commit_prefix:gsub("%%", "%%%%")

  local notes_badge = #M._notes > 0 and string.format(" %%#DiagnosticWarn#[󰍨 %d draft]%%*", #M._notes) or ""
  local hints = st.commits
      and "([h/]h hunk • [f/]f file • [C/]C commit • <leader>ac draft • <leader>aS flush • gL msg • <leader>gx exit)"
    or "([h/]h hunk • [f/]f file • <leader>ac draft • <leader>aS flush • <leader>gq files • <leader>gx exit)"

  vim.wo[st.win].winbar = string.format(
    "%%#DiagnosticInfo#  %s%s (%d/%d) %s%s %%*%s %%#Comment#%s%%*",
    commit_prefix,
    name_display,
    st.file_idx,
    #st.files,
    stat_str,
    status_tag,
    notes_badge,
    hints
  )
end

function M.nav_hunk(dir)
  local diff = ensure_minidiff()
  if not diff then
    return
  end
  diff.goto_hunk(dir > 0 and "next" or "prev")
  vim.cmd("normal! zz")
end

local function review_edit_file_at_line()
  local st = M._state
  if not st then
    return
  end
  local f = st.files[st.file_idx]
  if not f then
    return
  end
  local full = st.cwd .. "/" .. f.path
  if vim.fn.filereadable(full) ~= 1 then
    vim.notify("GitReview: file does not exist in working tree: " .. f.path, vim.log.levels.WARN)
    return
  end
  local lnum = api.nvim_win_get_cursor(0)[1]
  M.close()
  vim.cmd("edit " .. vim.fn.fnameescape(full))
  pcall(api.nvim_win_set_cursor, 0, { lnum, 0 })
  vim.cmd("normal! zz")
end

function M.show_commit_message()
  local st = M._state
  local rev = (st and st.commits and st.commit_idx and st.commits[st.commit_idx] and st.commits[st.commit_idx].hash)
    or (st and st.target_rev)
    or "HEAD"
  local cwd = (st and st.cwd) or M.git_root()
  local lines = git_raw_lines({ "show", "--stat", "--format=fuller", rev }, cwd)
  if not lines or #lines == 0 then
    vim.notify("GitReview: unable to load commit message for " .. rev, vim.log.levels.WARN)
    return
  end
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "git"
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false

  local w = math.min(100, math.floor(vim.o.columns * 0.72))
  local h = math.min(#lines + 2, math.floor(vim.o.lines * 0.65))
  local win = api.nvim_open_win(buf, true, {
    relative = "editor",
    width = w,
    height = h,
    row = math.floor((vim.o.lines - h) / 2),
    col = math.floor((vim.o.columns - w) / 2),
    style = "minimal",
    border = "rounded",
    title = string.format(" Commit %s (q / <Esc> close) ", rev:sub(1, 8)),
    title_pos = "center",
  })
  local close_fn = function()
    if api.nvim_win_is_valid(win) then
      pcall(api.nvim_win_close, win, true)
    end
  end
  vim.keymap.set("n", "q", close_fn, { buffer = buf, silent = true, nowait = true })
  vim.keymap.set("n", "<Esc>", close_fn, { buffer = buf, silent = true, nowait = true })
end

local function attach_review_keymaps(st, buf, is_readonly)
  clear_buf_keymaps(st)
  st.active_buf = buf

  set_review_map(st, buf, "n", "]f", function()
    M.file_step(1)
  end, "GitReview: Next Changed File")
  set_review_map(st, buf, "n", "[f", function()
    M.file_step(-1)
  end, "GitReview: Prev Changed File")
  set_review_map(st, buf, "n", "]h", function()
    M.nav_hunk(1)
  end, "GitReview: Next Hunk")
  set_review_map(st, buf, "n", "[h", function()
    M.nav_hunk(-1)
  end, "GitReview: Prev Hunk")
  set_review_map(st, buf, "n", "]C", function()
    M.stride_step(1)
  end, "GitReview: Next Commit (Stride)")
  set_review_map(st, buf, "n", "[C", function()
    M.stride_step(-1)
  end, "GitReview: Prev Commit (Stride)")
  set_review_map(st, buf, "n", "gL", M.show_commit_message, "GitReview: Show Commit Message")

  if is_readonly then
    set_review_map(st, buf, "n", "q", M.close, "GitReview: Exit Review Mode")
    set_review_map(st, buf, "n", "gf", review_edit_file_at_line, "GitReview: Edit File at Line")
  end
end

local function render_current_file(st)
  if not api.nvim_win_is_valid(st.win) then
    st.win = require("utils.ai").find_editor_win()
  end
  local f = st.files[st.file_idx]
  if not f then
    return
  end

  local win = st.win
  api.nvim_set_current_win(win)

  local is_readonly = st.target_rev ~= nil or f.status == "D" or f.binary == true
  local display_buf
  local base_lines
  local commit_short = (st.commits and st.commit_idx and st.commits[st.commit_idx] and st.commits[st.commit_idx].short)
    or (st.target_rev and st.target_rev:sub(1, 8))
    or nil

  if f.binary then
    display_buf = make_scratch_buf(st, {
      string.format("Binary file changed: %s (%s)", f.path, f.status),
      "",
      "Press ]f / [f to jump files, or <leader>gq to pick a file.",
    }, nil, nil)
  elseif f.status == "D" then
    local old_p = f.old_path or f.path
    local del_lines = git_raw_lines({ "show", st.base_rev .. ":" .. old_p }, st.cwd) or {}
    local vname = string.format("gitreview://%s:%s", st.base_rev:sub(1, 8), old_p)
    display_buf = make_scratch_buf(st, del_lines, vname, old_p)
    api.nvim_buf_clear_namespace(display_buf, ns_deleted, 0, -1)
    for l = 0, math.max(0, #del_lines - 1) do
      api.nvim_buf_set_extmark(display_buf, ns_deleted, l, 0, {
        line_hl_group = "MiniDiffOverDelete",
      })
    end
  elseif not st.target_rev then
    local full = st.cwd .. "/" .. f.path
    vim.cmd("silent edit " .. vim.fn.fnameescape(full))
    display_buf = api.nvim_get_current_buf()
    st.pinned_bufs[display_buf] = true
    if f.status == "A" or f.status == "?" then
      base_lines = {}
    else
      base_lines = git_raw_lines({ "show", st.base_rev .. ":" .. (f.old_path or f.path) }, st.cwd) or {}
    end
  else
    local tgt_lines = git_raw_lines({ "show", st.target_rev .. ":" .. f.path }, st.cwd) or {}
    local vname = string.format("gitreview://%s:%s", commit_short or st.target_rev:sub(1, 8), f.path)
    display_buf = make_scratch_buf(st, tgt_lines, vname, f.path)
    if f.status == "A" then
      base_lines = {}
    else
      base_lines = git_raw_lines({ "show", st.base_rev .. ":" .. (f.old_path or f.path) }, st.cwd) or {}
    end
  end

  if api.nvim_win_get_buf(win) ~= display_buf then
    api.nvim_win_set_buf(win, display_buf)
  end

  vim.b[display_buf].git_review_relpath = f.path
  vim.b[display_buf].git_review_cwd = st.cwd
  vim.b[display_buf].git_review_commit = commit_short

  restore_all_pinned(st, display_buf)
  wipe_scratch_bufs(st, display_buf)
  attach_review_keymaps(st, display_buf, is_readonly)
  render_notes_for_buf(display_buf)
  update_winbar(st)

  if base_lines ~= nil then
    apply_minidiff_overlay(display_buf, base_lines, function(data)
      if M._state ~= st or not api.nvim_win_is_valid(win) or api.nvim_win_get_buf(win) ~= display_buf then
        return
      end
      local first = data and data.hunks and data.hunks[1]
      if first then
        pcall(api.nvim_win_set_cursor, win, { math.max(1, first.buf_start), 0 })
        api.nvim_win_call(win, function()
          vim.cmd("normal! zz")
        end)
      end
    end)
  else
    pcall(api.nvim_win_set_cursor, win, { 1, 0 })
  end
end

function M.refresh()
  local st = M._state
  if not st or st.target_rev then
    return
  end
  local cur_path = st.files[st.file_idx] and st.files[st.file_idx].path or nil
  local files = collect_changed_files(st.cwd, st.base_rev, nil)
  if #files == 0 then
    M.close()
    return
  end
  st.files = files
  st.file_idx = 1
  if cur_path then
    for i, f in ipairs(files) do
      if f.path == cur_path then
        st.file_idx = i
        break
      end
    end
  end
  render_current_file(st)
end

function M.close()
  local st = M._state
  if not st then
    local diff = ensure_minidiff()
    local data = diff and diff.get_buf_data(0)
    if data and data.overlay then
      pcall(diff.toggle_overlay, 0)
    end
    return
  end

  M._state = nil
  clear_buf_keymaps(st)
  restore_all_pinned(st, nil)

  if api.nvim_win_is_valid(st.win) then
    vim.wo[st.win].winbar = st.orig_winbar or ""
    local cur_buf = api.nvim_win_get_buf(st.win)
    if vim.tbl_contains(st.scratch_bufs or {}, cur_buf) then
      api.nvim_win_call(st.win, function()
        local alt = vim.fn.bufnr("#")
        if alt > 0 and api.nvim_buf_is_valid(alt) and vim.bo[alt].buflisted then
          vim.cmd("silent buffer " .. alt)
        else
          vim.cmd("silent enew")
        end
      end)
    end
  end

  wipe_scratch_bufs(st)
  vim.notify("GitReview: exited inline review mode", vim.log.levels.INFO)
end

local function start_session(opts)
  local files = collect_changed_files(opts.cwd, opts.base_rev, opts.target_rev)
  if #files == 0 then
    vim.notify("GitReview: no changed files for " .. opts.label, vim.log.levels.INFO)
    return false
  end

  local prev_winbar = ""
  local win
  if M._state and api.nvim_win_is_valid(M._state.win) then
    win = M._state.win
    prev_winbar = M._state.orig_winbar or ""
    clear_buf_keymaps(M._state)
    restore_all_pinned(M._state, nil)
    wipe_scratch_bufs(M._state)
  else
    win = require("utils.ai").find_editor_win()
    prev_winbar = vim.wo[win].winbar or ""
  end

  local file_idx = 1
  local target_rel = opts.preferred_path
  if not target_rel then
    local cur_name = api.nvim_buf_get_name(api.nvim_win_get_buf(win))
    if cur_name ~= "" and not cur_name:match("^%w+://") then
      local ok_rel, rel = pcall(vim.fs.relpath, opts.cwd, cur_name)
      if ok_rel and rel and rel ~= "" then
        target_rel = rel
      end
    end
  end
  if target_rel then
    for i, f in ipairs(files) do
      if f.path == target_rel then
        file_idx = i
        break
      end
    end
  end

  ---@type GitReviewState
  local st = {
    mode = opts.mode,
    cwd = opts.cwd,
    win = win,
    orig_winbar = prev_winbar,
    base_rev = opts.base_rev,
    target_rev = opts.target_rev,
    label = opts.label,
    files = files,
    file_idx = file_idx,
    commits = opts.commits,
    commit_idx = opts.commit_idx,
    range_label = opts.range_label,
    scratch_bufs = {},
    pinned_bufs = {},
  }
  M._state = st
  render_current_file(st)
  return true
end

-- ─── Public Entrypoints ──────────────────────────────────────────────────────

function M.toggle_working_diff()
  if M.is_active() then
    M.close()
    return
  end
  local cwd = M.git_root()
  if not rev_exists("HEAD", cwd) then
    vim.notify("GitReview: not in a Git repo with commits", vim.log.levels.WARN)
    return
  end
  start_session({
    mode = "working",
    cwd = cwd,
    base_rev = "HEAD",
    target_rev = nil,
    label = "Working Tree",
  })
end

function M.review_against_base(base_ref)
  local cwd = M.git_root()
  local base = (base_ref and base_ref ~= "") and base_ref or M.resolve_base_ref(cwd)
  local mb = (git_lines({ "merge-base", base, "HEAD" }, cwd) or {})[1] or base
  if
    start_session({
      mode = "base",
      cwd = cwd,
      base_rev = mb,
      target_rev = nil,
      label = base .. "...HEAD",
    })
  then
    vim.notify(
      string.format("GitReview: %s...HEAD (%d file(s), live editable)", base, #M._state.files),
      vim.log.levels.INFO
    )
  end
end

function M.diff_since_checkpoint()
  local cwd = M.git_root()
  local cp = M._checkpoints[cwd]
  if not cp then
    vim.notify(
      "GitReview: no AI checkpoint saved for this repo yet (<leader>gC to snapshot, or auto-saved on <leader>aS)",
      vim.log.levels.WARN
    )
    return
  end
  if
    start_session({
      mode = "checkpoint",
      cwd = cwd,
      base_rev = cp.sha,
      target_rev = nil,
      label = "AI Turn (" .. cp.time .. ")",
    })
  then
    vim.notify(
      string.format("GitReview: changes since %s at %s (%d file(s))", cp.label, cp.time, #M._state.files),
      vim.log.levels.INFO
    )
  end
end

local function open_stride_index(cwd, commits, idx, range_label, preferred_path)
  local c = commits[idx]
  if not c then
    return
  end
  local parent = parent_or_empty_tree(c.hash, cwd)
  local ok = start_session({
    mode = "commit",
    cwd = cwd,
    base_rev = parent,
    target_rev = c.hash,
    label = c.short,
    commits = commits,
    commit_idx = idx,
    range_label = range_label,
    preferred_path = preferred_path,
  })
  if ok then
    vim.notify(
      string.format("Commit [%d/%d] %s — %s (%d file(s))", idx, #commits, c.short, c.subject, #M._state.files),
      vim.log.levels.INFO
    )
  end
end

function M.stride_open(custom_range, cwd)
  cwd = cwd or M.git_root()
  local commits, range_label, start_idx = {}, custom_range or "", 1
  if custom_range and custom_range ~= "" then
    commits = collect_commits(custom_range, cwd)
  else
    local base = M.resolve_base_ref(cwd)
    local ahead_range = base .. "..HEAD"
    commits = collect_commits(ahead_range, cwd)
    if #commits > 0 then
      range_label = ahead_range
      start_idx = 1
    else
      commits = collect_commits("HEAD", cwd, 50)
      range_label = "recent HEAD"
      start_idx = #commits
    end
  end
  if #commits == 0 then
    vim.notify("GitReview: no commits found for commit stride", vim.log.levels.WARN)
    return
  end
  open_stride_index(cwd, commits, start_idx, range_label)
end

function M.stride_from_commit(commit, cwd, preferred_path)
  cwd = cwd or M.git_root()
  local full = (git_lines({ "rev-parse", "--verify", commit .. "^{commit}" }, cwd) or {})[1]
  if not full then
    vim.notify("GitReview: invalid commit `" .. tostring(commit) .. "`", vim.log.levels.ERROR)
    return
  end
  local commits = collect_commits(full .. "~25..HEAD", cwd)
  if #commits == 0 then
    commits = collect_commits(full, cwd, 30)
  end
  local found_idx
  for i, c in ipairs(commits) do
    if c.hash == full then
      found_idx = i
      break
    end
  end
  if not found_idx then
    commits = collect_commits(full, cwd, 40)
    found_idx = #commits
  end
  if #commits == 0 then
    vim.notify("GitReview: unable to resolve history for " .. commit, vim.log.levels.WARN)
    return
  end
  open_stride_index(cwd, commits, found_idx or #commits, "commit stride", preferred_path)
end

function M.review_range(rev_a, rev_b, cwd)
  cwd = cwd or M.git_root()
  local short_a, short_b = rev_a:sub(1, 8), rev_b:sub(1, 8)
  if
    start_session({
      mode = "range",
      cwd = cwd,
      base_rev = rev_a,
      target_rev = rev_b,
      label = short_a .. ".." .. short_b,
    })
  then
    vim.notify(string.format("GitReview: %s..%s (%d file(s))", short_a, short_b, #M._state.files), vim.log.levels.INFO)
  end
end

function M.stride_step(delta)
  local st = M._state
  if not st or not st.commits or not st.commit_idx then
    M.stride_open()
    return
  end
  local next_idx = st.commit_idx + delta
  if next_idx < 1 then
    vim.notify(string.format("Commit Stride: already at oldest commit [1/%d]", #st.commits), vim.log.levels.WARN)
    return
  elseif next_idx > #st.commits then
    vim.notify(
      string.format("Commit Stride: already at newest commit [%d/%d]", #st.commits, #st.commits),
      vim.log.levels.WARN
    )
    return
  end
  local cur_file = st.files[st.file_idx] and st.files[st.file_idx].path or nil
  open_stride_index(st.cwd, st.commits, next_idx, st.range_label or "commit stride", cur_file)
end

function M.file_step(delta)
  local st = M._state
  if not st or #st.files == 0 then
    vim.notify("GitReview: no active review session (press <leader>gd or <leader>gc)", vim.log.levels.WARN)
    return
  end
  st.file_idx = ((st.file_idx - 1 + delta) % #st.files) + 1
  render_current_file(st)
end

function M.open_fullscreen_diff(rev_base, rev_target, relpath, cwd)
  local st = M._state
  cwd = cwd or (st and st.cwd) or M.git_root()
  local f = st and st.files[st.file_idx] or nil
  local rel = relpath or (f and f.path) or (M.resolve_buf_path(0))
  if not rel then
    vim.notify("GitReview: no file to diff side-by-side", vim.log.levels.WARN)
    return
  end
  local base = rev_base or (st and st.base_rev) or "HEAD"
  local target = rev_target or (st and st.target_rev) or nil
  local old_rel = (f and f.old_path) or rel

  local left_lines = git_raw_lines({ "show", base .. ":" .. old_rel }, cwd) or {}
  vim.cmd("tabnew")
  local right_win = api.nvim_get_current_win()
  if target then
    local right_lines = git_raw_lines({ "show", target .. ":" .. rel }, cwd) or {}
    local rbuf = api.nvim_create_buf(false, true)
    vim.bo[rbuf].buftype = "nofile"
    vim.bo[rbuf].bufhidden = "wipe"
    api.nvim_buf_set_lines(rbuf, 0, -1, false, right_lines)
    vim.bo[rbuf].modifiable = false
    vim.bo[rbuf].filetype = vim.filetype.match({ filename = rel, buf = rbuf }) or ""
    api.nvim_win_set_buf(right_win, rbuf)
  else
    vim.cmd("edit " .. vim.fn.fnameescape(cwd .. "/" .. rel))
  end

  vim.cmd("leftabove vnew")
  local lbuf = api.nvim_get_current_buf()
  vim.bo[lbuf].buftype = "nofile"
  vim.bo[lbuf].bufhidden = "wipe"
  api.nvim_buf_set_lines(lbuf, 0, -1, false, left_lines)
  vim.bo[lbuf].modifiable = false
  vim.bo[lbuf].filetype = vim.filetype.match({ filename = old_rel, buf = lbuf }) or ""
  vim.cmd("diffthis")
  api.nvim_set_current_win(right_win)
  vim.cmd("diffthis")

  for _, b in ipairs({ lbuf, api.nvim_win_get_buf(right_win) }) do
    if vim.bo[b].buftype == "nofile" then
      vim.keymap.set("n", "q", "<Cmd>tabclose<CR>", { buffer = b, silent = true, nowait = true })
    end
  end
end

-- ─── MiniPick Git Pickers ────────────────────────────────────────────────────

function M.pick_files()
  local st = M._state
  if not st or #st.files == 0 then
    M.toggle_working_diff()
    st = M._state
    if not st or #st.files == 0 then
      return
    end
  end

  local status_hl = {
    A = "MiniDiffSignAdd",
    ["?"] = "MiniDiffSignAdd",
    M = "MiniDiffSignChange",
    R = "DiagnosticInfo",
    C = "DiagnosticInfo",
    D = "MiniDiffSignDelete",
  }

  local items = {}
  for idx, f in ipairs(st.files) do
    local mark = (idx == st.file_idx) and "▸" or " "
    local stat = f.binary and string.format("%-11s", "Bin") or string.format("+%-4d -%-4d", f.added, f.deleted)
    local disp = f.old_path and (f.old_path .. " → " .. f.path) or f.path
    table.insert(items, {
      idx = idx,
      file_entry = f,
      text = string.format("%s %s %s %s", mark, f.status, stat, disp),
    })
  end

  local MiniPick = require("mini.pick")
  MiniPick.start({
    source = {
      name = string.format(" Changed Files — %s [%d] (<Tab> diff preview)", st.label, #items),
      items = items,
      show = function(buf_id, items_to_show, q)
        MiniPick.default_show(buf_id, items_to_show, q)
        api.nvim_buf_clear_namespace(buf_id, ns_pick, 0, -1)
        for row, item in ipairs(items_to_show) do
          local f = item.file_entry
          local l = row - 1
          local mlen = (item.idx == st.file_idx) and #"▸" or 1
          local status_col = mlen + 1
          local stat_col = status_col + 2
          api.nvim_buf_set_extmark(buf_id, ns_pick, l, 0, {
            end_col = mlen,
            hl_group = "DiagnosticInfo",
            priority = 150,
          })
          api.nvim_buf_set_extmark(buf_id, ns_pick, l, status_col, {
            end_col = status_col + 1,
            hl_group = status_hl[f.status] or "Normal",
            priority = 150,
          })
          if not f.binary then
            api.nvim_buf_set_extmark(buf_id, ns_pick, l, stat_col, {
              end_col = stat_col + 5,
              hl_group = f.added > 0 and "MiniDiffSignAdd" or "Comment",
              priority = 150,
            })
            api.nvim_buf_set_extmark(buf_id, ns_pick, l, stat_col + 6, {
              end_col = stat_col + 11,
              hl_group = f.deleted > 0 and "MiniDiffSignDelete" or "Comment",
              priority = 150,
            })
          end
        end
      end,
      preview = function(buf_id, item)
        local f = item.file_entry
        local diff_args
        if f.status == "?" then
          diff_args = { "diff", "--no-index", "--", "/dev/null", f.path }
        elseif st.target_rev then
          diff_args = { "diff", st.base_rev, st.target_rev, "--", f.old_path or f.path, f.path }
        else
          diff_args = { "diff", st.base_rev, "--", f.old_path or f.path, f.path }
        end
        local out = vim.system(vim.list_extend({ "git", "--no-pager", "-C", st.cwd }, diff_args), { text = true }):wait()
        local lines = vim.split(out.stdout or "", "\n", { plain = true })
        vim.bo[buf_id].filetype = "diff"
        api.nvim_buf_set_lines(buf_id, 0, -1, false, #lines > 0 and lines or { "(no textual diff)" })
      end,
      choose = function(item)
        if not item then
          return
        end
        vim.schedule(function()
          if M._state then
            M._state.file_idx = item.idx
            render_current_file(M._state)
          end
        end)
      end,
    },
  })
end

function M.pick_commits(opts)
  opts = opts or {}
  local cwd = opts.cwd or M.git_root()
  local args = { "log", "-n", "120", "--date=short", "--format=%H\x1f%h\x1f%ad\x1f%an\x1f%s" }
  if opts.extra_args then
    vim.list_extend(args, opts.extra_args)
  end
  local raw = git_lines(args, cwd)
  if not raw or #raw == 0 then
    vim.notify("GitReview: no commits found", vim.log.levels.WARN)
    return
  end

  local items = {}
  for _, line in ipairs(raw) do
    local p = vim.split(line, "\x1f", { plain = true })
    if p[1] and p[1] ~= "" then
      local hash, short, dt, author, subj = p[1], p[2] or p[1]:sub(1, 8), p[3] or "", p[4] or "", p[5] or ""
      table.insert(items, {
        hash = hash,
        short = short,
        text = string.format("%-9s %s  %-16s %s", short, dt, author:sub(1, 16), subj),
      })
    end
  end

  local MiniPick = require("mini.pick")
  MiniPick.start({
    source = {
      name = (opts.title or " Git Commits") .. " (<CR> 1-tab stride • <C-x>+2+<M-CR> range • <Tab> preview)",
      items = items,
      preview = function(buf_id, item)
        local lines = git_raw_lines({ "show", "--stat", "-p", item.hash }, cwd) or { "(unable to load commit)" }
        vim.bo[buf_id].filetype = "git"
        api.nvim_buf_set_lines(buf_id, 0, -1, false, lines)
      end,
      choose = function(item)
        if not item then
          return
        end
        vim.schedule(function()
          M.stride_from_commit(item.hash, cwd, opts.preferred_path)
        end)
      end,
      choose_marked = function(marked)
        if not marked or #marked == 0 then
          return
        end
        vim.schedule(function()
          if #marked >= 2 then
            local a, b = marked[1].hash, marked[#marked].hash
            local is_a_anc = git_lines({ "merge-base", "--is-ancestor", a, b }, cwd) ~= nil
            local older, newer = is_a_anc and a or b, is_a_anc and b or a
            M.review_range(parent_or_empty_tree(older, cwd), newer, cwd)
          else
            M.stride_from_commit(marked[1].hash, cwd, opts.preferred_path)
          end
        end)
      end,
    },
    mappings = {
      choose_in_vsplit = "",
      fullscreen = {
        char = "<C-v>",
        func = function()
          local m = MiniPick.get_picker_matches()
          local item = m and m.current
          if item then
            vim.schedule(function()
              M.open_fullscreen_diff(parent_or_empty_tree(item.hash, cwd), item.hash, opts.preferred_path, cwd)
            end)
          end
          return true
        end,
      },
    },
  })
end

function M.file_history(is_visual)
  local buf = api.nvim_get_current_buf()
  local rel, cwd = M.resolve_buf_path(buf)
  local full = (rel and cwd) and (cwd .. "/" .. rel) or api.nvim_buf_get_name(buf)
  if not full or full == "" or vim.fn.filereadable(full) ~= 1 then
    vim.notify("GitReview: current buffer is not a tracked file on disk", vim.log.levels.WARN)
    return
  end
  if is_visual then
    local l1, l2 = current_line_range()
    M.pick_commits({
      title = string.format(" Line History %s:L%d-L%d", vim.fs.basename(full), l1, l2),
      cwd = cwd,
      preferred_path = rel,
      extra_args = { "-s", "-L", string.format("%d,%d:%s", l1, l2, full) },
    })
  else
    M.pick_commits({
      title = " File History " .. vim.fs.basename(full),
      cwd = cwd,
      preferred_path = rel,
      extra_args = { "--follow", "--", rel or full },
    })
  end
end

function M.pick_branch_review()
  local cwd = M.git_root()
  local raw = git_lines(
    {
      "for-each-ref",
      "--sort=-committerdate",
      "--format=%(refname:short)\x1f%(objectname:short)\x1f%(subject)",
      "refs/heads",
      "refs/remotes",
    },
    cwd
  )
  if not raw or #raw == 0 then
    vim.notify("GitReview: no branches found", vim.log.levels.WARN)
    return
  end

  local items = {}
  for _, line in ipairs(raw) do
    local p = vim.split(line, "\x1f", { plain = true })
    if p[1] and p[1] ~= "" and not p[1]:match("/HEAD$") then
      table.insert(items, {
        branch = p[1],
        text = string.format("%-34s %-9s %s", p[1], p[2] or "", p[3] or ""),
      })
    end
  end

  local MiniPick = require("mini.pick")
  MiniPick.start({
    source = {
      name = " Review vs Branch (<CR> 1-tab diff • <C-s> commit stride • <Tab> log)",
      items = items,
      preview = function(buf_id, item)
        local lines = git_raw_lines({ "log", "--oneline", "-n", "30", item.branch .. "..HEAD" }, cwd) or {}
        if #lines == 0 then
          lines = { "(HEAD has no commits ahead of " .. item.branch .. ")" }
        end
        vim.bo[buf_id].filetype = "git"
        api.nvim_buf_set_lines(buf_id, 0, -1, false, lines)
      end,
      choose = function(item)
        if item then
          vim.schedule(function()
            M.review_against_base(item.branch)
          end)
        end
      end,
    },
    mappings = {
      choose_in_split = "",
      stride = {
        char = "<C-s>",
        func = function()
          local m = MiniPick.get_picker_matches()
          local item = m and m.current
          if item then
            vim.schedule(function()
              M.stride_open(item.branch .. "..HEAD", cwd)
            end)
          end
          return true
        end,
      },
    },
  })
end

function M.setup()
  local group = api.nvim_create_augroup("git_review_minidiff", { clear = true })

  api.nvim_create_autocmd("BufEnter", {
    group = group,
    callback = function(ev)
      render_notes_for_buf(ev.buf)
    end,
  })

  api.nvim_create_autocmd("FileChangedShellPost", {
    group = group,
    callback = function()
      if M.is_active() and not M._state.target_rev then
        vim.schedule(function()
          if M.is_active() then
            local st = M._state
            local f = st.files[st.file_idx]
            if f then
              local updated = collect_changed_files(st.cwd, st.base_rev, nil)
              for _, uf in ipairs(updated) do
                if uf.path == f.path then
                  f.added, f.deleted = uf.added, uf.deleted
                  break
                end
              end
              update_winbar(st)
            end
          end
        end)
      end
    end,
  })
end

return M
