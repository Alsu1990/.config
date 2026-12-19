local add = vim.pack.add
local now, now_if_args, later = Config.now, Config.now_if_args, Config.later

-- Colorschemes (Cyberdream muted default; Kanagawa configured as lazy backup) =
now(function()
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

later(function()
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

-- Tree-sitter (parsers + native vim.treesitter.start; `diff` bundled in 0.13) =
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

-- Language Servers (native Neovim 0.13 vim.lsp.config / vim.lsp.enable) ======
now_if_args(function()
  add({
    "https://github.com/neovim/nvim-lspconfig",
    "https://github.com/mason-org/mason.nvim",
  })

  require("mason").setup()

  -- Add any extra servers here (and install via :Mason)
  vim.lsp.enable({
    "lua_ls",
    "clangd",
    "ruff",
    "ty",
    "bashls",
  })
  vim.lsp.inlay_hint.enable(true)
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

-- Markdown Rendering (render-markdown.nvim — native mini.icons + cyberdream) =
later(function()
  add({ "https://github.com/MeanderingProgrammer/render-markdown.nvim" })
  require("render-markdown").setup({
    completions = { lsp = { enabled = true } },
    latex = { enabled = false },
    heading = { sign = false },
    code = {
      sign = false,
      width = "block",
      right_pad = 2,
    },
    pipe_table = { preset = "round" },
  })
end)

-- Git Diff & History (diffview.nvim — bottom list file panel, 2-pane diff) ===
later(function()
  add({ "https://github.com/sindrets/diffview.nvim" })
  require("diffview").setup({
    enhanced_diff_hl = true,
    use_icons = true,
    file_panel = {
      listing_style = "list",
      win_config = {
        position = "bottom",
        height = 10,
      },
    },
    file_history_panel = {
      win_config = {
        position = "bottom",
        height = 12,
      },
    },
    keymaps = {
      file_panel = {
        { "n", "q", "<cmd>DiffviewClose<cr>", { desc = "Close Diffview" } },
      },
      file_history_panel = {
        { "n", "q", "<cmd>DiffviewClose<cr>", { desc = "Close Diffview" } },
      },
    },
  })
end)

-- Fuzzy Picker (fzf-lua — always-on live preview + native Sidekick bridge) ===
later(function()
  add({ "https://github.com/ibhagwan/fzf-lua" })
  local fzf = require("fzf-lua")

  fzf.setup({
    "default-title",
    defaults = {
      file_icons = "mini",
    },
    winopts = {
      height = 0.85,
      width = 0.88,
      row = 0.40,
      col = 0.50,
      border = "rounded",
      preview = {
        border = "rounded",
        layout = "flex",
        flip_columns = 120,
        horizontal = "right:55%",
        vertical = "down:45%",
        scrollbar = "float",
      },
    },
    keymap = {
      builtin = {
        true,
        ["<C-d>"] = "preview-page-down",
        ["<C-u>"] = "preview-page-up",
      },
      fzf = {
        true,
        ["ctrl-d"] = "preview-page-down",
        ["ctrl-u"] = "preview-page-up",
      },
    },
    actions = {
      files = {
        true,
        -- Send selected/marked file(s) from any file/grep/buffer picker straight to OpenCode
        ["alt-a"] = function(selected, opts)
          require("sidekick.cli.picker.fzf-lua").send(selected, opts)
        end,
      },
    },
    files = {
      cwd_prompt = false,
      formatter = "path.filename_first",
    },
    grep = {
      rg_glob = true,
      glob_flag = "--iglob",
      glob_separator = "%s%-%-%s",
    },
    lsp = {
      jump1 = true,
      includeDeclaration = true,
    },
    git = {
      commits = {
        actions = {
          ["ctrl-v"] = function(selected)
            local commit = selected[1] and selected[1]:match("^(%x+)")
            if commit then
              vim.cmd("DiffviewOpen " .. commit .. "^!")
            end
          end,
        },
      },
      bcommits = {
        actions = {
          ["ctrl-v"] = function(selected)
            local commit = selected[1] and selected[1]:match("^(%x+)")
            if commit then
              vim.cmd("DiffviewOpen " .. commit .. "^!")
            end
          end,
        },
      },
    },
  })

  fzf.register_ui_select(function(_, items)
    local h = math.max(0.15, math.min(0.70, (#items + 4) / vim.o.lines))
    return { winopts = { height = h, width = 0.60, row = 0.40 } }
  end)
end)

-- AI / OpenCode CLI (sidekick.nvim) ==========================================
later(function()
  add({ "https://github.com/folke/sidekick.nvim" })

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
      -- Neovim 0.13 `'autoread'` uses real-time OS file watchers natively.
      watch = false,
      picker = "fzf-lua",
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
        -- Neovim 0.13 `'winpinned'`: `:only` (`<C-w>o`) never closes OpenCode.
        wo = { winpinned = true },
        keys = {
          -- Free colliding `<C-...>` keys so OpenCode TUI receives them natively
          -- (`<C-p>` command palette, `<C-x>` leader, `<C-b>`/`<C-f>`/`<C-j>`/`<C-k>`).
          buffers = false,
          files = false,
          prompt = false,
          nav_up = false,
          nav_down = false,
          buffers_alt = { "<a-b>", "buffers", mode = "nt", desc = "attach buffer(s) via fzf-lua" },
          files_alt = { "<a-f>", "files", mode = "nt", desc = "attach file(s) via fzf-lua" },
          prompt_alt = { "<a-p>", "prompt", mode = "t", desc = "insert prompt or context" },
        },
      },
      prompts = {
        plan = "Draft a clear, step-by-step implementation plan before editing any files for {this}.",
        diagnostics = "Help me fix the diagnostics in {file}:\n{diagnostics}",
        explain = "Explain {this}",
        fix = "Can you fix {this}?",
        review = "Review {file} for bugs, edge cases, and readability.",
        tests = "Write focused unit tests for {this}",
        refactor = "Suggest clean refactoring improvements for {this}",
      },
    },
  })
end)
