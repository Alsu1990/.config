-- stylua: ignore start

-- General ====================================================================
vim.g.mapleader   = " "
vim.g.autoformat  = false
vim.g.auto_root   = {
  ".git",
  "pyproject.toml",
  "Cargo.toml",
  "package.json",
  "go.mod",
  "CMakeLists.txt",
  "Makefile",
  "lua",
}

vim.o.clipboard   = "unnamedplus"  -- Use system clipboard
vim.o.mouse       = "a"            -- Enable mouse
vim.o.mousescroll = "ver:25,hor:6" -- Smooth mouse scroll
vim.o.switchbuf   = "usetab"       -- Reuse already open buffers when switching
vim.o.undofile    = true           -- Persistent undo
vim.o.autoread    = true           -- Reload buffers edited externally (e.g. by OpenCode)
vim.o.updatetime  = 250            -- Responsive CursorHold

vim.o.shada = "'100,<50,s10,:1000,/100,@100,h" -- Keep ShaDa compact for fast startup
vim.opt.sessionoptions:remove({ "terminal" })  -- Clean mini.sessions restores without stale terminals

-- UI =========================================================================
vim.o.cmdheight      = 0          -- Hide command bar when idle
vim.o.laststatus     = 3          -- Global statusline
vim.o.breakindent    = true       -- Preserve indent on wrapped lines
vim.o.breakindentopt = "list:-1"  -- Padding for wrapped list items
vim.o.cursorline     = true       -- Highlight current line
vim.o.cursorlineopt  = "screenline,number"
vim.o.linebreak      = true       -- Wrap lines cleanly at word boundaries
vim.o.list           = true       -- Subtle whitespace indicators
vim.o.number         = true       -- Show line numbers
vim.o.pumborder      = "rounded"  -- Rounded popup menu border (Neovim 0.12)
vim.o.pumheight      = 12         -- Compact completion popup height
vim.o.pummaxwidth    = 100        -- Cap popup menu width
vim.o.ruler          = false      -- Statusline shows location
vim.o.shortmess      = "CFOSWaco" -- Quiet completion & file messages
vim.o.showmode       = false      -- Statusline shows mode
vim.o.signcolumn     = "yes"      -- Always show signcolumn (prevents layout shift)
vim.o.splitbelow     = true       -- Horizontal splits open below
vim.o.splitkeep      = "screen"   -- Reduce scroll jump on split
vim.o.splitright     = true       -- Vertical splits open right
vim.o.winborder      = "rounded"  -- Rounded border on all floating windows (Neovim 0.12)
vim.o.wrap           = false      -- No soft wrap by default (toggle with \w)

vim.o.fillchars = "eob: ,fold:╌"
vim.o.listchars = "extends:…,nbsp:␣,precedes:…,tab:> "

-- Higher-precision diffs for native :diffsplit / mini.diff
vim.opt.diffopt:append({ "algorithm:histogram", "linematch:60" })

-- Folds ======================================================================
vim.o.foldlevel   = 10
vim.o.foldmethod  = "indent"
vim.o.foldnestmax = 10
vim.o.foldtext    = ""

-- Editing ====================================================================
vim.o.autoindent    = true
vim.o.expandtab     = true
vim.o.formatoptions = "rqnl1j"
vim.o.ignorecase    = true
vim.o.incsearch     = true
vim.o.infercase     = true
vim.o.shiftwidth    = 2
vim.o.smartcase     = true
vim.o.smartindent   = true
vim.o.spelloptions  = "camel"
vim.o.tabstop       = 2
vim.o.virtualedit   = "block"
vim.o.iskeyword     = "@,48-57,_,192-255,-"
vim.o.formatlistpat = [[^\s*[0-9\-\+\*]\+[\.\)]*\s\+]]

-- Native Neovim 0.12 Completion & Cmdline Autocompletion =====================
-- Buffer/window autocomplete runs on non-LSP buffers; LSP buffers disable word
-- `autocomplete` on LspAttach and auto-trigger via `vim.lsp.completion`.
vim.o.autocomplete      = true
vim.o.autocompletedelay = 80
vim.o.complete          = ".,w^5,b^5"
vim.o.completeopt       = "menuone,noselect,fuzzy,popup,nearest"
vim.o.completetimeout   = 100
vim.o.wildmode          = "noselect:lastused,full"
vim.o.wildoptions       = "pum,fuzzy"

-- Diagnostics ================================================================
local diagnostic_opts = {
  signs = {
    priority = 9999,
    severity = { min = "WARN", max = "ERROR" },
    text = {
      [vim.diagnostic.severity.ERROR] = " ",
      [vim.diagnostic.severity.WARN]  = " ",
      [vim.diagnostic.severity.HINT]  = " ",
      [vim.diagnostic.severity.INFO]  = " ",
    },
  },
  underline = { severity = { min = "HINT", max = "ERROR" } },
  virtual_lines = false,
  virtual_text = {
    prefix = "●",
    current_line = true,
    severity = { min = "ERROR", max = "ERROR" },
  },
  update_in_insert = false,
}

Config.later(function()
  vim.diagnostic.config(diagnostic_opts)
end)
-- stylua: ignore end
