-- stylua: ignore start

local map = function(mode, lhs, rhs, desc, opts)
  opts = opts or {}
  opts.desc = desc
  local modes = type(mode) == "table" and mode or vim.split(mode, "")
  vim.keymap.set(modes, lhs, rhs, opts)
end

-- General Mappings ===========================================================
map("n", "<Esc>", "<cmd>nohlsearch<cr>",        "Clear search highlights")
map("x", "<",     "<gv",                        "Indent left and keep visual selection")
map("x", ">",     ">gv",                        "Indent right and keep visual selection")
map("n", "z=",    "<cmd>Pick spellsuggest<cr>", "Pick spelling suggestions")

-- Native Completion & Cmdline Ergonomics ====================================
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

vim.keymap.set("c", "<Up>", function()
  return vim.fn.wildmenumode() == 1 and "<C-e><Up>" or "<Up>"
end, { expr = true, desc = "Cmdline history prev" })

vim.keymap.set("c", "<Down>", function()
  return vim.fn.wildmenumode() == 1 and "<C-e><Down>" or "<Down>"
end, { expr = true, desc = "Cmdline history next" })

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
  { mode = "n", keys = "<Leader>g", desc = "+ [G]it / Review" },
  { mode = "x", keys = "<Leader>g", desc = "+ [G]it / Review" },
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

map("n", "<leader><leader>", "<Cmd>Pick files<CR>",     "󰈞 Find Files")
map("n", "<leader>,",        "<Cmd>Pick buffers<CR>",   "󰓩 Find Buffers")
map("n", "<leader>/",        "<Cmd>Pick grep_live<CR>", " Grep Live")
map("n", "<leader>:",        "<Cmd>Pick history<CR>",   " Command History")
map("n", "<leader>e",        function() toggle_explorer(true) end,  "󰙅 Explorer (Current File)")
map("n", "<leader>E",        function() toggle_explorer(false) end, "󰙅 Explorer (CWD)")

-- ----------------------------------------------------------------------------
-- [A]I / OpenCode / Review -> AI
-- ----------------------------------------------------------------------------
map("n",  "<C-.>",      function() require("utils.ai").toggle() end,                         "Toggle OpenCode Split")
map("n",  "<leader>aa", function() require("utils.ai").toggle() end,                         "Toggle OpenCode Split")
map("nx", "<leader>ap", function() require("utils.ai").prompt() end,                         "Select Prompt → OpenCode")
map("n",  "<leader>af", function() require("utils.ai").send_file() end,                      "Send File → OpenCode")
map("nx", "<leader>at", function() require("utils.ai").send_location() end,                  "Send Location (@file :L..) → OpenCode")
map("n",  "<leader>aq", function() require("utils.ai").send_qf(false) end,                    "Send Current QF Item → OpenCode")
map("n",  "<leader>aQ", function() require("utils.ai").send_qf(true) end,                    "Send All QF Items → OpenCode")

-- ----------------------------------------------------------------------------
-- [B]uffers
-- ----------------------------------------------------------------------------
map("n", "<leader>bd", "<Cmd>lua MiniBufremove.delete()<CR>",        "Delete Buffer")
map("n", "<leader>bD", "<Cmd>lua MiniBufremove.delete(0, true)<CR>", "Delete Buffer!")
map("n", "<leader>bo", "<Cmd>%bd|e#|bd#<CR>",                        "Delete Other Buffers")

-- ----------------------------------------------------------------------------
-- [F]ind / Files
-- ----------------------------------------------------------------------------
map("n", "<leader>fr", "<Cmd>Pick oldfiles<CR>",     "Recent Files")
map("n", "<leader>fc", function() MiniPick.builtin.files({}, { source = { cwd = vim.fn.stdpath("config") } }) end, "Config Files")
map("n", "<leader>fT", "<Cmd>Pick colorschemes<CR>", "Colorschemes")

-- ----------------------------------------------------------------------------
-- [S]earch (MiniPick + MiniExtra)
-- ----------------------------------------------------------------------------
local toggle_quickfix = function()
  vim.cmd(vim.fn.getqflist({ winid = true }).winid ~= 0 and "cclose" or "copen")
end
local grep_visual = function()
  local saved = vim.fn.getreg('"')
  vim.cmd('normal! ""y')
  local text = vim.fn.getreg('"')
  vim.fn.setreg('"', saved)
  if text and text ~= "" then
    MiniPick.builtin.grep({ pattern = vim.trim(text) })
  end
end

map("n", "<leader>sw", function() MiniPick.builtin.grep({ pattern = vim.fn.expand("<cword>") }) end, "Grep Word Under Cursor")
map("x", "<leader>sw", grep_visual,                                       "Grep Visual Selection")
map("n", "<leader>sb", '<Cmd>Pick buf_lines scope="current"<CR>',         "Lines (buf)")
map("n", "<leader>sd", '<Cmd>Pick diagnostic scope="current"<CR>',        "Diagnostics (buf)")
map("n", "<leader>sD", '<Cmd>Pick diagnostic scope="all"<CR>',            "Diagnostics (workspace)")
map("n", "<leader>ss", '<Cmd>Pick lsp scope="document_symbol"<CR>',       "Symbols (document)")
map("n", "<leader>sS", '<Cmd>Pick lsp scope="workspace_symbol_live"<CR>', "Symbols (workspace)")
map("n", "<leader>st", function() MiniPick.builtin.grep({ pattern = "TODO|FIXME|HACK|NOTE" }) end, "Search TODO/FIXME")
map("n", "<leader>sh", "<Cmd>Pick help<CR>",                              "Help")
map("n", "<leader>sk", "<Cmd>Pick keymaps<CR>",                           "Keymaps")
map("n", "<leader>sR", "<Cmd>Pick resume<CR>",                            "Resume Last Picker")
map("n", "<leader>sq", toggle_quickfix,                                   "Quickfix List")

-- ----------------------------------------------------------------------------
-- [G]it / Neogit (operations) + Diffview (review)
-- ----------------------------------------------------------------------------
local neogit_popup = function(popup)
  return function()
    require("neogit").open({ popup })
  end
end

map("n", "<leader>gg", function() require("neogit").open() end,          "Neogit Status")
map("n", "<leader>gd", "<Cmd>DiffviewOpen<CR>",                          "Diffview: Working Changes")
map("n", "<leader>gD", function() require("utils.git").diff_against_base() end, "Diffview: Review vs Base")
map("n", "<leader>gc", neogit_popup("commit"),                           "Neogit Commit Popup")
map("n", "<leader>gl", neogit_popup("log"),                              "Neogit Log Popup")
map("n", "<leader>gf", "<Cmd>DiffviewFileHistory %<CR>",                 "Diffview: Current File History")
map("x", "<leader>gf", "<Cmd>'<,'>DiffviewFileHistory<CR>",              "Diffview: Selected Line History")
map("n", "<leader>gr", neogit_popup("branch"),                           "Neogit Branch / Review Popup")
map("n", "<leader>gq", "<Cmd>DiffviewToggleFiles<CR>",                   "Toggle Diffview File Panel")
map("n", "<leader>gv", "<Cmd>DiffviewOpen HEAD~1 --imply-local<CR>",     "Diffview: Last Commit")
map("n", "<leader>gx", "<Cmd>DiffviewClose<CR>",                         "Close Diffview")

-- ----------------------------------------------------------------------------
-- [C]ode / LSP / Diagnostics
-- ----------------------------------------------------------------------------
-- Free Neovim 0.11+ default `gr*` mappings so `gr` is instant Goto References
for _, key in ipairs({ "gra", "grn", "grr", "gri", "grt", "grx" }) do
  pcall(vim.keymap.del, "n", key)
  pcall(vim.keymap.del, "x", key)
end

map("n", "gd", '<Cmd>Pick lsp scope="definition"<CR>',     "Goto Definition")
map("n", "gD", '<Cmd>Pick lsp scope="declaration"<CR>',    "Goto Declaration")
map("n", "gr", '<Cmd>Pick lsp scope="references"<CR>',     "Goto References")
map("n", "gI", '<Cmd>Pick lsp scope="implementation"<CR>', "Goto Implementation")
map("n", "K",  "<Cmd>lua vim.lsp.buf.hover()<CR>",          "Hover Documentation")
map("n", "gK", "<Cmd>lua vim.lsp.buf.signature_help()<CR>", "Signature Help")

map("nx", "<leader>ca", "<Cmd>lua vim.lsp.buf.code_action()<CR>",   "Code Actions")
map("n",  "<leader>cr", "<Cmd>lua vim.lsp.buf.rename()<CR>",        "Rename Symbol")
map("nx", "<leader>cf", '<Cmd>lua require("conform").format()<CR>', "Format")
map("n",  "<leader>cd", "<Cmd>lua vim.diagnostic.open_float()<CR>", "Diagnostic Float")

map("n", "]e", function() vim.diagnostic.jump({ count = 1, severity = vim.diagnostic.severity.ERROR }) end,  "Next Error")
map("n", "[e", function() vim.diagnostic.jump({ count = -1, severity = vim.diagnostic.severity.ERROR }) end, "Prev Error")

-- ----------------------------------------------------------------------------
-- [\] Option & View Toggles (Extends mini.basics)
-- ----------------------------------------------------------------------------
map("n", "\\I", function() vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled()) end, "Toggle Inlay Hints")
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
