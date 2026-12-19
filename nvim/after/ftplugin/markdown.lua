-- Ignore floating windows and special buffers (e.g. nofile compose splits)
local is_floating = vim.api.nvim_win_get_config(0).relative ~= ""
if is_floating or vim.bo.buftype ~= "" then
  vim.opt_local.spell = false
  vim.opt_local.wrap = true
  return
end

-- Enable spelling and soft wrap for prose markdown files
vim.cmd("setlocal spell wrap")

-- Fold with tree-sitter
vim.cmd("setlocal foldmethod=expr foldexpr=v:lua.vim.treesitter.foldexpr()")

-- Disable built-in `gO` mapping in favor of 'mini.basics'
pcall(vim.keymap.del, "n", "gO", { buffer = 0 })

-- Markdown link surrounding in mini.surround
vim.b.minisurround_config = {
  custom_surroundings = {
    L = {
      input = { "%[().-()%]%(.-%)" },
      output = function()
        local link = require("mini.surround").user_input("Link: ")
        return { left = "[", right = "](" .. link .. ")" }
      end,
    },
  },
}
