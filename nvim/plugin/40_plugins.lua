local add = vim.pack.add
local now, now_if_args, later = Config.now, Config.now_if_args, Config.later

-- Colorschemes (Cyberdream muted default; Kanagawa configured as lazy backup) =
now(function()
  add({ "https://github.com/scottmckendry/cyberdream.nvim" })
  require("cyberdream").setup({
    variant = "muted",
    cache = false,
    transparent = false,
    saturation = 1,
    italic_comments = true,
    borderless_pickers = false,
    extensions = {
      default = true,
    },
  })
  vim.cmd.colorscheme("cyberdream")
end)

later(function()
  add({ "https://github.com/rebelot/kanagawa.nvim" })
  require("kanagawa").setup({
    compile = true,
    colors = {
      theme = { all = { ui = { bg_gutter = "none" } } },
    },
    theme = "wave",
    overrides = function(colors)
      local theme = colors.theme
      return {
        Pmenu = { fg = theme.ui.shade0, bg = theme.ui.bg_m1 },
        PmenuSel = { fg = "NONE", bg = theme.ui.bg_p1 },
        PmenuSbar = { bg = theme.ui.bg_m2 },
        PmenuThumb = { bg = theme.ui.bg_p1 },
        NormalFloat = { bg = theme.ui.bg_m1 },
        FloatBorder = { fg = theme.ui.shade0, bg = theme.ui.bg_m1 },
        FloatTitle = { fg = theme.ui.shade0, bg = theme.ui.bg_m1 },
      }
    end,
  })
end)

-- Tree-sitter (parsers + native vim.treesitter.start) ===================
now_if_args(function()
  Config.on_packchanged("nvim-treesitter", { "update" }, function()
    vim.cmd("TSUpdate")
  end, ":TSUpdate")

  add({ "https://github.com/nvim-treesitter/nvim-treesitter" })

  local languages = {
    "lua",
    "vimdoc",
    "markdown",
    "markdown_inline",
    "c",
    "cpp",
    "python",
    "bash",
    "make",
    "json",
    "yaml",
    "toml",
    "diff",
    "gitcommit",
  }

  local isnt_installed = function(lang)
    return #vim.api.nvim_get_runtime_file("parser/" .. lang .. ".*", false) == 0
  end
  local to_install = vim.tbl_filter(isnt_installed, languages)
  if #to_install > 0 then
    require("nvim-treesitter").install(to_install)
  end

  vim.treesitter.language.register("bash", { "sh", "zsh" })

  Config.new_autocmd("FileType", "*", function(ev)
    pcall(vim.treesitter.start, ev.buf)
  end, "Start tree-sitter")
end)

-- Language Servers (native vim.lsp.config / vim.lsp.enable) ======
now_if_args(function()
  add({ "https://github.com/mason-org/mason.nvim" })

  require("mason").setup()

  -- Add any extra servers here (and install via :Mason)
  vim.lsp.enable({
    "lua_ls",
    "clangd",
    "ruff",
    "ty",
    "bashls",
  })
  vim.lsp.log.set_level("error")
end)

-- Formatting (conform.nvim) ==================================================
later(function()
  add({ "https://github.com/stevearc/conform.nvim" })
  require("conform").setup({
    default_format_opts = {
      lsp_format = "fallback",
    },
    format_on_save = function()
      if not vim.g.autoformat then
        return nil
      end
      return { timeout_ms = 1000, lsp_format = "fallback" }
    end,
    formatters_by_ft = {
      lua = { "stylua" },
      sh = { "shfmt" },
      zsh = { "shfmt" },
      bash = { "shfmt" },
      python = { "ruff_format", "ruff_organize_imports" },
      c = { "clang_format" },
      cpp = { "clang_format" },
      json = { "prettier" },
      yaml = { "prettier" },
      markdown = { "prettier" },
    },
  })
end)

-- Git (Neogit for operations, Diffview for review) ===========================
later(function()
  add({
    "https://github.com/sindrets/diffview.nvim",
    "https://github.com/NeogitOrg/neogit",
  })

  require("diffview").setup({
    use_icons = false, -- MiniIcons mocks nvim-web-devicons; stay dependency-free
    enhanced_diff_hl = true,
    view = {
      default = { layout = "diff2_horizontal", disable_diagnostics = false },
      file_history = { layout = "diff2_horizontal", disable_diagnostics = false },
    },
  })

  require("neogit").setup({
    kind = "tab",
    integrations = {
      diffview = true,
      mini_pick = true,
    },
    diff_viewer = "diffview",
  })
end)

-- AI / OpenCode CLI (sidekick.nvim) ==========================================
later(function()
  add({ "https://github.com/folke/sidekick.nvim" })
  local ai = require("utils.ai")

  local opencode_format = function(_, str)
    -- Close OpenCode's `@file` autocomplete popup cleanly after mention insertion
    if not str:find("\n") and (str:match("@[%S]+$") or str:match(":L%d+[-:CL%d]*$")) then
      return str .. " "
    end
    return str
  end
  local opencode_env = { OPENCODE_THEME = "system" }

  require("sidekick").setup({
    nes = { enabled = false },
    copilot = { status = { enabled = false } },
    cli = {
      mux = { backend = "tmux", enabled = false },
      tools = {
        opencode = {
          cmd = { "opencode" },
          is_proc = "\\<opencode\\>",
          native_scroll = true,
          env = opencode_env,
          format = opencode_format,
        },
        opencode_continue = {
          cmd = { "opencode", "--continue" },
          is_proc = "\\<opencode\\>",
          native_scroll = true,
          env = opencode_env,
          format = opencode_format,
        },
      },
      win = {
        layout = "right",
        split = { width = 0.45 },
        keys = {
          -- Free colliding `<C-...>` keys so OpenCode TUI receives them natively
          -- (`<C-p>` command palette, `<C-x>` leader, `<C-b>`/`<C-f>`/`<C-j>`/`<C-k>`).
          buffers = false,
          files = false,
          prompt = false,
          nav_up = false,
          nav_down = false,
          -- Native `MiniPick` file/buffer attachers (multi-mark with `<C-x>` + `<M-CR>`)
          buffers_alt = {
            "<a-b>",
            function(t)
              ai.sidekick_pick("buffers", t)
            end,
            mode = "nt",
            desc = "attach buffer(s) via MiniPick",
          },
          files_alt = {
            "<a-f>",
            function(t)
              ai.sidekick_pick("files", t)
            end,
            mode = "nt",
            desc = "attach file(s) via MiniPick",
          },
          prompt_alt = { "<a-p>", "prompt", mode = "t", desc = "insert prompt or context" },
        },
      },
      prompts = {
        plan = "Draft a clear, step-by-step implementation plan before editing any files for {this}.",
        review_hunk = "Review this diff hunk for bugs, edge cases, and readability:\n{selection}",
        fix_hunk = "Help me improve or fix this diff hunk:\n{selection}",
        diagnostics = "Help me fix the diagnostics in {file}:\n{diagnostics}",
        explain = "Explain {this}",
        fix = "Can you fix {this}?",
        tests = "Write focused unit tests for {this}",
        refactor = "Suggest clean refactoring improvements for {this}",
      },
    },
  })
end)
