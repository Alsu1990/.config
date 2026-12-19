-- Astral's ty Python type checker & language server (Neovim 0.12 vim.lsp.config)
return {
  cmd = { "ty", "server" },
  filetypes = { "python" },
  root_markers = {
    "pyproject.toml",
    "ty.toml",
    "ruff.toml",
    ".ruff.toml",
    "pyrightconfig.json",
    "setup.py",
    "setup.cfg",
    "requirements.txt",
    ".git",
  },
  settings = {},
}
