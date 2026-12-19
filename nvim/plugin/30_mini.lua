local now, now_if_args, later = Config.now, Config.now_if_args, Config.later

-- Core UI & Presets (Early) ==================================================

-- General baseline presets (window <C-h/j/k/l> in normal mode, Alt move, \ toggles)
now(function()
  require("mini.basics").setup({
    options = { basic = false },
    mappings = {
      windows = true,
      move_with_alt = true,
    },
  })
end)

-- Icons (also powers native 0.12 vim.lsp.completion kind icons via tweak_lsp_kind)
now(function()
  local ext3_blocklist = { scm = true, txt = true, yml = true }
  local ext4_blocklist = { json = true, yaml = true }
  require("mini.icons").setup({
    use_file_extension = function(ext, _)
      return not (ext3_blocklist[ext:sub(-3)] or ext4_blocklist[ext:sub(-4)])
    end,
  })

  later(MiniIcons.mock_nvim_web_devicons)
  later(MiniIcons.tweak_lsp_kind)
end)

-- Notifications & Neovim 0.12 ui2 message routing
now(function()
  require("mini.notify").setup()
  vim.notify = MiniNotify.make_notify()

  pcall(function()
    require("vim._core.ui2").enable({
      enable = true,
      msg = {
        targets = {
          ["default"] = "msg",
          ["echo"] = "msg",
          ["echomsg"] = "msg",
          ["lua_print"] = "msg",
          ["undo"] = "msg",
          ["search_cmd"] = "cmd",
          ["search_count"] = "cmd",
          ["confirm"] = "cmd",
        },
        msg = {
          timeout = 3500,
          height = 0.40,
        },
      },
    })
  end)
end)

-- Statusline (with attached LSPs, enclosing Treesitter scope, macro & AI badge)
now(function()
  local statusline = require("mini.statusline")

  local function get_lsp_status()
    local clients = vim.lsp.get_clients({ bufnr = 0 })
    if #clients == 0 then
      return ""
    end
    local names = {}
    for _, client in ipairs(clients) do
      if client.name ~= "copilot" then
        table.insert(names, client.name)
      end
    end
    return #names > 0 and ("󰒋 " .. table.concat(names, ",")) or ""
  end

  local function get_code_scope()
    local ok, node = pcall(vim.treesitter.get_node)
    if not ok or not node then
      return ""
    end
    while node do
      local t = node:type()
      if
        t:find("function")
        or t:find("method")
        or t:find("class")
        or t:find("struct")
        or t:find("module")
      then
        local r = node:range()
        local line = vim.trim(vim.api.nvim_buf_get_lines(0, r, r + 1, false)[1] or "")
        local name = line:match("([%w_.:]+)%s*=%s*function")
          or line:match("function%s+([%w_.:]+)")
          or line:match("def%s+([%w_.:]+)")
          or line:match("fn%s+([%w_.:]+)")
          or line:match("func%s+([%w_.:]+)")
          or line:match("class%s+([%w_.:]+)")
          or line:match("struct%s+([%w_.:]+)")
        if name then
          return "󰊕 " .. name
        end
      end
      node = node:parent()
    end
    return ""
  end

  local function get_macro()
    local reg = vim.fn.reg_recording()
    return reg ~= "" and ("󰑋 @" .. reg) or ""
  end

  local function get_ai_status()
    local st = package.loaded["sidekick.status"]
    if not st then
      return ""
    end
    local ok, sessions = pcall(st.cli)
    if not ok or type(sessions) ~= "table" or #sessions == 0 then
      return ""
    end
    return #sessions > 1 and ("󰚩 ×" .. #sessions) or "󰚩"
  end

  local function get_filename()
    if vim.bo.buftype == "terminal" then
      return "%t"
    end
    if statusline.is_truncated(60) then
      return "%t%m%r"
    end
    return "%f%m%r"
  end

  statusline.setup({
    content = {
      active = function()
        local mode, mode_hl = statusline.section_mode({ trunc_width = 60 })
        local git = statusline.section_git({ trunc_width = 40 })
        local diff = statusline.section_diff({ trunc_width = 75 })
        local diagnostics = vim.trim(statusline.section_diagnostics({
          trunc_width = 75,
          icon = "",
          signs = { ERROR = " ", WARN = " ", INFO = " ", HINT = " " },
        }))
        local filename = get_filename()
        local fileinfo = statusline.section_fileinfo({ trunc_width = 120 })
        local location = statusline.section_location({ trunc_width = 75 })
        local search = statusline.section_searchcount({ trunc_width = 75 })

        return statusline.combine_groups({
          { hl = mode_hl, strings = { mode } },
          { hl = "MiniStatuslineDevinfo", strings = { git, diff, diagnostics } },
          "%<",
          { hl = "MiniStatuslineFilename", strings = { filename } },
          { hl = "Comment", strings = { get_code_scope() } },
          "%=",
          { hl = "DiagnosticWarn", strings = { get_macro() } },
          { hl = "DiagnosticInfo", strings = { get_ai_status() } },
          { hl = "MiniStatuslineDevinfo", strings = { get_lsp_status() } },
          { hl = "MiniStatuslineFileinfo", strings = { fileinfo } },
          { hl = mode_hl, strings = { search, location } },
        })
      end,
    },
  })
end)

-- Tabline
now(function()
  require("mini.tabline").setup()
end)

-- File Explorer & Core Helpers ===============================================
now_if_args(function()
  require("mini.files").setup({ windows = { preview = true } })

  local add_marks = function()
    MiniFiles.set_bookmark("c", vim.fn.stdpath("config"), { desc = "Config" })
    MiniFiles.set_bookmark("p", vim.fn.stdpath("data") .. "/site/pack/core/opt", { desc = "Plugins" })
    MiniFiles.set_bookmark("w", vim.fn.getcwd, { desc = "Working directory" })
  end
  Config.new_autocmd("User", "MiniFilesExplorerOpen", add_marks, "Add MiniFiles bookmarks")
end)

now_if_args(function()
  require("mini.misc").setup()

  local launch_cwd = vim.fn.getcwd()
  MiniMisc.setup_auto_root(vim.g.auto_root, function()
    return launch_cwd
  end)
  MiniMisc.setup_restore_cursor()

  if #vim.api.nvim_list_uis() > 0 then
    MiniMisc.setup_termbg_sync()
  end
end)

-- Deferred Essentials ========================================================
later(function()
  require("mini.extra").setup()
end)

later(function()
  local ai = require("mini.ai")
  ai.setup({
    custom_textobjects = {
      B = MiniExtra.gen_ai_spec.buffer(),
      F = ai.gen_spec.treesitter({ a = "@function.outer", i = "@function.inner" }),
    },
    search_method = "cover",
  })
end)

later(function()
  -- Free `[c`/`]c` (native diff change jump), `[C`/`]C` (Neovim 0.13 multicursor),
  -- and `[i`/`]i` (handled by mini.indentscope).
  require("mini.bracketed").setup({
    comment = { suffix = "" },
    indent = { suffix = "" },
  })
end)

later(function()
  require("mini.bufremove").setup()
end)

-- Key clue popup (which-key replacement)
later(function()
  local miniclue = require("mini.clue")
  miniclue.setup({
    window = {
      delay = 180,
      config = function(bufnr)
        local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
        local max_len = 0
        for _, line in ipairs(lines) do
          max_len = math.max(max_len, vim.fn.strwidth(line))
        end
        return {
          border = "rounded",
          width = math.min(math.max(max_len + 2, 32), 52),
        }
      end,
    },
    clues = {
      Config.leader_group_clues,
      miniclue.gen_clues.builtin_completion(),
      miniclue.gen_clues.g(),
      miniclue.gen_clues.marks(),
      miniclue.gen_clues.registers({ show_contents = true }),
      miniclue.gen_clues.square_brackets(),
      miniclue.gen_clues.windows({ submode_resize = true }),
      miniclue.gen_clues.z(),
    },
    triggers = {
      { mode = { "n", "x" }, keys = "<Leader>" },
      { mode = "n", keys = "\\" },
      { mode = { "n", "x" }, keys = "[" },
      { mode = { "n", "x" }, keys = "]" },
      { mode = "i", keys = "<C-x>" },
      { mode = { "n", "x" }, keys = "g" },
      { mode = { "n", "x" }, keys = "'" },
      { mode = { "n", "x" }, keys = "`" },
      { mode = { "n", "x" }, keys = '"' },
      { mode = { "i", "c" }, keys = "<C-r>" },
      { mode = "n", keys = "<C-w>" },
      { mode = { "n", "x" }, keys = "s" },
      { mode = { "n", "x" }, keys = "z" },
      { mode = "o", keys = "i" },
      { mode = "o", keys = "a" },
      { mode = "x", keys = "i" },
      { mode = "x", keys = "a" },
    },
  })
end)

-- Git hunks (line-number highlighting so LSP/review signs stay unobstructed in signcolumn)
later(function()
  require("mini.diff").setup({
    view = {
      style = "number",
    },
    options = {
      algorithm = "histogram",
      indent_heuristic = true,
      linematch = 60,
    },
  })
end)

-- Git CLI integration (`:Git`, `MiniGit.show_at_cursor`, range history)
later(function()
  require("mini.git").setup()
end)

-- Pattern highlights (TODO / FIXME / HACK / NOTE / hex colors)
later(function()
  local hipatterns = require("mini.hipatterns")
  hipatterns.setup({
    highlighters = {
      fixme = { pattern = "%f[%w]()FIXME%(?[^%):]*%)?:?()", group = "MiniHipatternsFixme" },
      hack = { pattern = "%f[%w]()HACK%(?[^%):]*%)?:?()", group = "MiniHipatternsHack" },
      todo = { pattern = "%f[%w]()TODO%(?[^%):]*%)?:?()", group = "MiniHipatternsTodo" },
      note = { pattern = "%f[%w]()NOTE%(?[^%):]*%)?:?()", group = "MiniHipatternsNote" },
      hex_color = hipatterns.gen_highlighter.hex_color(),
    },
  })
end)

later(function()
  require("mini.input").setup()
end)

later(function()
  require("mini.pairs").setup({ modes = { command = true } })
end)

-- Multi-step Insert/Select ergonomics for native 0.12 completion + vim.snippet + mini.pairs
later(function()
  local map_multistep = require("mini.keymap").map_multistep
  map_multistep({ "i", "s" }, "<Tab>", { "vimsnippet_next", "pmenu_next" })
  map_multistep({ "i", "s" }, "<S-Tab>", { "vimsnippet_prev", "pmenu_prev" })
  map_multistep("i", "<CR>", { "pmenu_accept", "minipairs_cr" })
  map_multistep("i", "<BS>", { "minipairs_bs" })
end)

later(function()
  require("mini.surround").setup()
end)

-- Editing & Navigation Enhancements ==========================================
later(function()
  require("mini.align").setup()
end)

later(function()
  require("mini.cmdline").setup({
    autocomplete = { delay = 50 },
  })
end)

later(function()
  require("mini.cursorword").setup()
end)

later(function()
  local indentscope = require("mini.indentscope")
  indentscope.setup({
    symbol = "│",
    draw = {
      delay = 50,
      animation = indentscope.gen_animation.none(),
    },
  })
end)

later(function()
  require("mini.jump").setup()
end)

later(function()
  -- Use `gs` instead of `<CR>` so Quickfix, Diffview, and cmdwin `<CR>` stay untouched.
  require("mini.jump2d").setup({
    mappings = {
      start_jumping = "gs",
    },
    view = {
      dim = true,
      n_steps_ahead = 2,
    },
  })
end)

later(function()
  require("mini.move").setup()
end)

later(function()
  -- Global named sessions in stdpath('data')/session (no stray Session.vim files in repos).
  require("mini.sessions").setup({
    autoread = false,
    autowrite = true,
    file = "",
  })
end)

later(function()
  require("mini.splitjoin").setup()
end)

later(function()
  require("mini.trailspace").setup()
end)

later(function()
  require("mini.visits").setup()
end)
