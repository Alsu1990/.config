-- stylua: ignore start

local map = function(mode, lhs, rhs, desc, opts)
  opts = opts or {}
  opts.desc = desc
  local modes = type(mode) == "table" and mode or vim.split(mode, "")
  vim.keymap.set(modes, lhs, rhs, opts)
end

-- General Mappings ===========================================================
-- Note: Neovim 0.13 native `z=` delegates to `vim.ui.select()` (fzf-lua).
-- `<C-l>` is used for right-window navigation, so `<Esc>` clears both search
-- highlights and Neovim 0.13 native multicursors (`gQ` can still restore them).
local mc_ns = vim.api.nvim_create_namespace("nvim.multicursor")
map("n", "<Esc>", function()
  vim.cmd("nohlsearch")
  vim.api.nvim_buf_clear_namespace(0, mc_ns, 0, -1)
end, "Clear search highlights & multicursors")
map("x", "<",     "<gv",                 "Indent left and keep visual selection")
map("x", ">",     ">gv",                 "Indent right and keep visual selection")

-- Native Completion & Cmdline Ergonomics =====================================
map("i", "<C-Space>", function()
  if #vim.lsp.get_clients({ bufnr = 0, method = "textDocument/completion" }) > 0 then
    vim.lsp.completion.get()
  else
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<C-n>", true, false, true), "n", false)
  end
end, "Trigger LSP / buffer completion")

map("i", "<C-s>", function()
  vim.lsp.buf.signature_help()
end, "Signature Help (Insert)")

-- Terminal ===================================================================
-- Keep `<C-p>`, `<C-x>`, `<C-j>`, `<C-k>`, `<C-f>`, `<C-b>` UNMAPPED in terminal
-- mode so OpenCode TUI receives them natively inside Sidekick.
map("t",  "<Esc><Esc>", "<C-\\><C-n>",       "Exit terminal mode")
map("t",  "<C-h>",      "<cmd>wincmd h<CR>", "Go to Left Window")
map("t",  "<C-l>",      "<cmd>wincmd l<CR>", "Go to Right Window")
map("nt", "<C-/>",      function() require("utils.terminal").toggle_terminal() end, "Toggle Floating Terminal")
map("nt", "<C-_>",      function() require("utils.terminal").toggle_terminal() end, "Toggle Floating Terminal")

-- Buffers & Registers ========================================================
map("n", "[p", '<Cmd>exe "iput! " . v:register<CR>', "Paste Above")
map("n", "]p", '<Cmd>exe "iput "  . v:register<CR>', "Paste Below")
map("n", "H",  "<cmd>bprevious<cr>",                 "Prev Buffer")
map("n", "L",  "<cmd>bnext<cr>",                     "Next Buffer")

-- Leader Group Clues (mini.clue) =============================================
Config.leader_group_clues = {
  { mode = "n", keys = "<Leader>a", desc = "+󰚩 [A]i / OpenCode" },
  { mode = "x", keys = "<Leader>a", desc = "+󰚩 [A]i / OpenCode" },
  { mode = "n", keys = "<Leader>b", desc = "+󰓩 [B]uffer" },
  { mode = "n", keys = "<Leader>c", desc = "+ [C]ode / LSP" },
  { mode = "x", keys = "<Leader>c", desc = "+ [C]ode / LSP" },
  { mode = "n", keys = "<Leader>f", desc = "+󰈞 [F]ind / Files" },
  { mode = "n", keys = "<Leader>g", desc = "+ [G]it / Diffview" },
  { mode = "x", keys = "<Leader>g", desc = "+ [G]it / Diffview" },
  { mode = "n", keys = "<Leader>s", desc = "+ [S]earch" },
  { mode = "x", keys = "<Leader>s", desc = "+ [S]earch" },
}

-- Top-Level Quick Access =====================================================
local toggle_explorer = function(use_buf)
  if not (MiniFiles and MiniFiles.close()) then
    local path = use_buf and vim.api.nvim_buf_get_name(0) or ""
    if path ~= "" and vim.fn.filereadable(path) == 1 then
      MiniFiles.open(path)
    else
      MiniFiles.open()
    end
  end
end

map("n", "<leader><leader>", "<Cmd>FzfLua files<CR>",           "󰈞 Find Files")
map("n", "<leader>,",        "<Cmd>FzfLua buffers<CR>",         "󰓩 Find Buffers")
map("n", "<leader>/",        "<Cmd>FzfLua live_grep_glob<CR>",  " Grep Live (rg -- glob)")
map("n", "<leader>:",        "<Cmd>FzfLua command_history<CR>", " Command History")
map("n", "<leader>e",        function() toggle_explorer(true) end,  "󰙅 Explorer (Current File)")
map("n", "<leader>E",        function() toggle_explorer(false) end, "󰙅 Explorer (CWD)")

-- ----------------------------------------------------------------------------
-- [A]I / OpenCode
-- ----------------------------------------------------------------------------
map("n",  "<C-.>",      function() require("utils.ai").toggle() end,        "Toggle OpenCode Split")
map("n",  "<leader>aa", function() require("utils.ai").toggle() end,        "Toggle OpenCode Split")
map("nx", "<leader>ap", function() require("utils.ai").prompt() end,        "Select Prompt → OpenCode")
map("n",  "<leader>af", function() require("utils.ai").send_file() end,     "Send File → OpenCode")
map("nx", "<leader>at", function() require("utils.ai").send_this() end,     "Send Location / Selection → OpenCode")
map("n",  "<leader>aq", function() require("utils.ai").send_qf(false) end,  "Send Current QF Item → OpenCode")
map("n",  "<leader>aQ", function() require("utils.ai").send_qf(true) end,   "Send All QF Items → OpenCode")

-- ----------------------------------------------------------------------------
-- [B]uffers
-- ----------------------------------------------------------------------------
map("n", "<leader>bd", "<Cmd>lua MiniBufremove.delete()<CR>",        "Delete Buffer")
map("n", "<leader>bD", "<Cmd>lua MiniBufremove.delete(0, true)<CR>", "Delete Buffer!")
map("n", "<leader>bo", "<Cmd>%bd|e#|bd#<CR>",                        "Delete Other Buffers")

-- ----------------------------------------------------------------------------
-- [F]ind / Files / Visits / Sessions
-- ----------------------------------------------------------------------------
local save_session = function()
  local default_name = vim.fs.basename(vim.fn.getcwd())
  vim.ui.input({ prompt = "Save session as: ", default = default_name }, function(name)
    if name and vim.trim(name) ~= "" then
      MiniSessions.write(vim.trim(name))
    end
  end)
end

local pick_visits = function(label)
  local fzf = require("fzf-lua")
  local make_entry = require("fzf-lua.make_entry")
  local paths = MiniVisits.list_paths(
    nil,
    label and { filter = function(d) return d.labels and d.labels[label] end } or nil
  )
  if #paths == 0 then
    vim.notify("MiniVisits: no visited paths recorded yet", vim.log.levels.INFO)
    return
  end
  local cwd = vim.fn.getcwd()
  local entries = vim.tbl_map(function(p)
    local ok_r, rel = pcall(vim.fs.relpath, cwd, p)
    return (ok_r and rel and rel ~= "" and not rel:match("^%.%.")) and rel or p
  end, paths)
  fzf.fzf_exec(entries, {
    prompt = label and ("Visits[" .. label .. "]> ") or "Visits> ",
    previewer = "builtin",
    fn_transform = function(x)
      return make_entry.file(x, { file_icons = "mini", color_icons = true })
    end,
    actions = fzf.config.globals.actions.files,
  })
end

local pick_visit_labels = function()
  local fzf = require("fzf-lua")
  local labels = MiniVisits.list_labels()
  if #labels == 0 then
    vim.notify("MiniVisits: no visit labels yet (use <leader>fa to label current file)", vim.log.levels.INFO)
    return
  end
  fzf.fzf_exec(labels, {
    prompt = "Visit Labels> ",
    actions = {
      ["default"] = function(selected)
        if selected and selected[1] then
          pick_visits(selected[1])
        end
      end,
    },
  })
end

map("n", "<leader>fr", "<Cmd>FzfLua oldfiles<CR>",       "Recent Files")
map("n", "<leader>fv", function() pick_visits() end,     "Visited Files (Frecency)")
map("n", "<leader>fV", pick_visit_labels,                "Visit Labels")
map("n", "<leader>fa", function() MiniVisits.add_label() end, "Add Visit Label")
map("n", "<leader>fs", function() MiniSessions.select("read") end, "Restore Session")
map("n", "<leader>fS", save_session,                     "Save Session")
map("n", "<leader>fc", function() require("fzf-lua").files({ cwd = vim.fn.stdpath("config") }) end, "Config Files")
map("n", "<leader>fT", "<Cmd>FzfLua colorschemes<CR>",   "Colorschemes")

-- ----------------------------------------------------------------------------
-- [S]earch (fzf-lua)
-- ----------------------------------------------------------------------------
local toggle_quickfix = function()
  vim.cmd(vim.fn.getqflist({ winid = true }).winid ~= 0 and "cclose" or "copen")
end

map("n", "<leader>sp", "<Cmd>FzfLua builtin<CR>",                    "All Pickers (fzf-lua builtin)")
map("n", "<leader>sg", "<Cmd>FzfLua global<CR>",                     "Global Omnibar (files/bufs/LSP)")
map("n", "<leader>sw", "<Cmd>FzfLua grep_cword<CR>",                 "Grep Word Under Cursor")
map("x", "<leader>sw", "<Cmd>FzfLua grep_visual<CR>",                "Grep Visual Selection")
map("n", "<leader>sb", "<Cmd>FzfLua lgrep_curbuf<CR>",               "Lines (buf)")
map("n", "<leader>sB", "<Cmd>FzfLua lines<CR>",                      "Lines (all open buffers)")
map("n", "<leader>sd", "<Cmd>FzfLua diagnostics_document<CR>",       "Diagnostics (buf)")
map("n", "<leader>sD", "<Cmd>FzfLua diagnostics_workspace<CR>",      "Diagnostics (workspace)")
map("n", "<leader>ss", "<Cmd>FzfLua lsp_document_symbols<CR>",       "Symbols (document)")
map("n", "<leader>sS", "<Cmd>FzfLua lsp_live_workspace_symbols<CR>", "Symbols (workspace)")
map("n", "<leader>sT", "<Cmd>FzfLua treesitter<CR>",                 "Treesitter Symbols (buf)")
map("n", "<leader>st", function() require("fzf-lua").grep({ search = "TODO|FIXME|HACK|NOTE", no_esc = true }) end, "Search TODO/FIXME")
map("n", "<leader>su", "<Cmd>FzfLua undotree<CR>",                   "Undo Tree (Diff Preview)")
map("n", '<leader>s"', "<Cmd>FzfLua registers<CR>",                  "Registers")
map("n", "<leader>sm", "<Cmd>FzfLua marks<CR>",                      "Marks")
map("n", "<leader>sj", "<Cmd>FzfLua jumps<CR>",                      "Jumplist")
map("n", "<leader>sh", "<Cmd>FzfLua helptags<CR>",                   "Help")
map("n", "<leader>sH", "<Cmd>FzfLua highlights<CR>",                 "Highlight Groups")
map("n", "<leader>sk", "<Cmd>FzfLua keymaps<CR>",                    "Keymaps")
map("n", "<leader>sC", "<Cmd>FzfLua commands<CR>",                   "Commands")
map("n", "<leader>sM", "<Cmd>FzfLua manpages<CR>",                   "Man Pages")
map("n", "<leader>s/", "<Cmd>FzfLua search_history<CR>",             "Search History")
map("n", "<leader>sa", "<Cmd>FzfLua autocmds<CR>",                   "Autocommands")
map("n", "<leader>sR", "<Cmd>FzfLua resume<CR>",                     "Resume Last Picker")
map("n", "<leader>sq", toggle_quickfix,                              "Toggle Quickfix List")
map("n", "<leader>sQ", "<Cmd>FzfLua quickfix<CR>",                   "Quickfix Items (fzf-lua)")

-- ----------------------------------------------------------------------------
-- [G]it (LazyGit + Diffview + fzf-lua Glance Pickers + MiniGit/MiniDiff)
-- ----------------------------------------------------------------------------
local toggle_diffview = function()
  local ok, lib = pcall(require, "diffview.lib")
  if ok and lib.get_current_view() then
    vim.cmd("DiffviewClose")
  else
    vim.cmd("DiffviewOpen")
  end
end

local diffview_against_base = function()
  local root = vim.fs.root(0, { ".git" }) or vim.fn.getcwd()
  local base
  local res = vim.system(
    { "git", "-C", root, "symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD" },
    { text = true }
  ):wait()
  if res.code == 0 and res.stdout then
    base = vim.trim(res.stdout)
  else
    for _, cand in ipairs({ "origin/main", "origin/master", "HEAD~1" }) do
      if vim.system({ "git", "-C", root, "rev-parse", "--verify", "--quiet", cand }):wait().code == 0 then
        base = cand
        break
      end
    end
  end
  if not base or base == "" then
    vim.notify("Diffview: could not detect remote base ref", vim.log.levels.WARN)
    return
  end
  vim.cmd("DiffviewOpen " .. base .. "...HEAD")
end

map("n",  "<leader>gg", function() require("utils.terminal").toggle_lazygit() end, "LazyGit (Float)")
map("n",  "<leader>gd", toggle_diffview,                                           "Toggle Diffview (Working Tree)")
map("n",  "<leader>gD", diffview_against_base,                                     "Diffview vs Remote Base")
map("n",  "<leader>gf", "<Cmd>DiffviewFileHistory %<CR>",                          "Diffview File History")
map("x",  "<leader>gf", ":'<,'>DiffviewFileHistory<CR>",                           "Diffview Line-Range History")
map("n",  "<leader>gF", "<Cmd>DiffviewFileHistory<CR>",                            "Diffview Repo History")
map("n",  "<leader>gx", "<Cmd>DiffviewClose<CR>",                                  "Close Diffview")
map("n",  "<leader>gl", "<Cmd>FzfLua git_commits<CR>",           "Git Commits (fzf-lua)")
map("n",  "<leader>gL", "<Cmd>FzfLua git_bcommits<CR>",          "Git Buffer Commits (fzf-lua)")
map("n",  "<leader>gh", "<Cmd>FzfLua git_hunks<CR>",             "Git Hunks (fzf-lua)")
map("n",  "<leader>gm", "<Cmd>FzfLua git_status<CR>",            "Git Status / Modified (fzf-lua)")
map("n",  "<leader>gb", "<Cmd>FzfLua git_branches<CR>",          "Git Branches (fzf-lua)")
map("n",  "<leader>gB", "<Cmd>FzfLua git_blame<CR>",             "Git Blame (fzf-lua)")
map("n",  "<leader>gw", "<Cmd>FzfLua git_worktrees<CR>",         "Git Worktrees (fzf-lua)")
map("n",  "<leader>gS", "<Cmd>FzfLua git_stash<CR>",             "Git Stash (fzf-lua)")
map("nx", "<leader>gs", "<Cmd>lua MiniGit.show_at_cursor()<CR>", "Git Show at Cursor (MiniGit)")

-- ----------------------------------------------------------------------------
-- [C]ode / LSP / Diagnostics
-- ----------------------------------------------------------------------------
-- Free Neovim 0.11+ default `gr*` mappings so `gr` is instant Goto References
for _, key in ipairs({ "gra", "grn", "grr", "gri", "grt", "grx" }) do
  pcall(vim.keymap.del, "n", key)
  pcall(vim.keymap.del, "x", key)
end

map("n", "gd", "<Cmd>FzfLua lsp_definitions<CR>",     "Goto Definition")
map("n", "gD", "<Cmd>FzfLua lsp_declarations<CR>",    "Goto Declaration")
map("n", "gr", "<Cmd>FzfLua lsp_references<CR>",      "Goto References")
map("n", "gR", "<Cmd>FzfLua lsp_finder<CR>",          "LSP Finder (Defs/Refs/Impl)")
map("n", "gI", "<Cmd>FzfLua lsp_implementations<CR>", "Goto Implementation")
map("n", "gy", "<Cmd>FzfLua lsp_typedefs<CR>",        "Goto Type Definition")
map("n", "K",  "<Cmd>lua vim.lsp.buf.hover()<CR>",          "Hover Documentation")
map("n", "gK", "<Cmd>lua vim.lsp.buf.signature_help()<CR>", "Signature Help")

map("nx", "<leader>ca", "<Cmd>FzfLua lsp_code_actions<CR>",         "Code Actions (Preview)")
map("n",  "<leader>ci", "<Cmd>FzfLua lsp_incoming_calls<CR>",       "LSP Incoming Calls")
map("n",  "<leader>co", "<Cmd>FzfLua lsp_outgoing_calls<CR>",       "LSP Outgoing Calls")
map("n",  "<leader>cr", "<Cmd>lua vim.lsp.buf.rename()<CR>",        "Rename Symbol")
map("nx", "<leader>cf", '<Cmd>lua require("conform").format()<CR>', "Format")
map("n",  "<leader>ct", function()
  MiniTrailspace.trim()
  MiniTrailspace.trim_last_lines()
end, "Trim Trailing Whitespace")
map("n",  "<leader>cd", "<Cmd>lua vim.diagnostic.open_float()<CR>", "Diagnostic Float")

map("n", "]e", function() vim.diagnostic.jump({ count = 1, severity = vim.diagnostic.severity.ERROR }) end,  "Next Error")
map("n", "[e", function() vim.diagnostic.jump({ count = -1, severity = vim.diagnostic.severity.ERROR }) end, "Prev Error")

-- ----------------------------------------------------------------------------
-- [\] Option & View Toggles (Extends mini.basics)
-- ----------------------------------------------------------------------------
map("n", "\\I", function() vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled()) end, "Toggle Inlay Hints")
map("n", "\\m", "<Cmd>RenderMarkdown buf_toggle<CR>",                                         "Toggle Markdown Rendering")
map("n", "\\g", function() MiniDiff.toggle_overlay() end,                                      "Toggle Diff Overlay")
map("n", "\\z", function() MiniMisc.zoom() end,                                                "Toggle Window Zoom")
map("n", "\\k", function() vim.wo.colorcolumn = vim.wo.colorcolumn == "" and "+1" or "" end,   "Toggle Colorcolumn")
map("n", "\\D", function()
  vim.diagnostic.config({ virtual_lines = not vim.diagnostic.config().virtual_lines })
end, "Toggle Diagnostic Virtual Lines")
map("n", "\\f", function()
  vim.g.autoformat = not (vim.g.autoformat == nil and true or vim.g.autoformat)
  vim.notify("Autoformat: " .. (vim.g.autoformat and "enabled" or "disabled"))
end, "Toggle Autoformat")

-- stylua: ignore end
