-- Lua Language Server configuration (Neovim 0.12 vim.lsp.config)
return {
  cmd = { "lua-language-server" },
  filetypes = { "lua" },
  root_markers = {
    ".luarc.json",
    ".luarc.jsonc",
    ".stylua.toml",
    "stylua.toml",
    ".git",
  },
  settings = {
    Lua = {
      runtime = {
        version = "LuaJIT",
        pathStrict = true,
        path = vim.split(package.path, ";"),
      },
      workspace = {
        checkThirdParty = false,
        library = {
          vim.env.VIMRUNTIME,
          "${3rd}/luv/library",
          vim.fn.stdpath("data") .. "/site/pack/core/opt/mini.nvim/lua",
        },
        pullMode = "background",
      },
      completion = {
        callSnippet = "Replace",
      },
      diagnostics = {
        globals = { "vim" },
      },
      format = {
        enable = false, -- Handled by stylua via conform.nvim
      },
      hint = {
        enable = true,
        arrayIndex = "Disable",
        paramName = "All",
        paramType = true,
        setType = true,
      },
    },
  },
}
