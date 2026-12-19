-- Autocommands ===============================================================

-- Don't auto-wrap comments and don't insert comment leader after hitting 'o'.
Config.new_autocmd("FileType", nil, function()
  vim.cmd("setlocal formatoptions-=c formatoptions-=o")
end, "Proper 'formatoptions'")

-- Open Help and Man pages in a right vertical split
Config.new_autocmd("FileType", { "help", "man" }, function()
  vim.cmd("wincmd L")
  vim.cmd("vertical resize 85")
end, "Open help in vertical split")

-- Quick exit from utility buffers with 'q'
Config.new_autocmd("FileType", {
  "help",
  "man",
  "qf",
  "query",
  "checkhealth",
  "lspinfo",
  "startuptime",
  "mininotify*",
}, function(args)
  vim.bo[args.buf].buflisted = false
  vim.keymap.set("n", "q", "<Cmd>close<CR>", { buffer = args.buf, silent = true, nowait = true })
end, "Close utility windows with 'q'")

-- Disable visual guides (indentscope / cursorword) on non-code utility & terminal buffers
Config.new_autocmd("FileType", {
  "help",
  "man",
  "qf",
  "query",
  "checkhealth",
  "lspinfo",
  "startuptime",
  "mininotify*",
  "minifiles",
  "fzf",
  "sidekick_terminal",
  "DiffviewFiles",
  "DiffviewFileHistory",
  "mason",
}, function(args)
  vim.b[args.buf].miniindentscope_disable = true
  vim.b[args.buf].minicursorword_disable = true
end, "Disable indentscope and cursorword on utility buffers")

Config.new_autocmd("TermOpen", "*", function(args)
  vim.b[args.buf].miniindentscope_disable = true
  vim.b[args.buf].minicursorword_disable = true
end, "Disable indentscope and cursorword on terminal buffers")

-- Native Neovim 0.12 LSP completion on LspAttach (auto-triggers while typing)
local lsp_cmp_timer = vim.uv.new_timer()

Config.new_autocmd("LspAttach", "*", function(ev)
  local client = vim.lsp.get_client_by_id(ev.data.client_id)
  if not client then
    return
  end
  if client:supports_method("textDocument/completion") then
    -- Disable word-based `autocomplete` on LSP buffers so member access isn't
    -- cluttered by buffer words; trigger LSP on server triggerCharacters AND
    -- debounced keyword typing via `vim.lsp.completion.get()`.
    vim.bo[ev.buf].autocomplete = false
    vim.lsp.completion.enable(true, client.id, ev.buf, { autotrigger = true })

    local buf = ev.buf
    local grp = vim.api.nvim_create_augroup("native_lsp_autotrigger_" .. buf, { clear = true })

    vim.api.nvim_create_autocmd("InsertCharPre", {
      group = grp,
      buffer = buf,
      desc = "Auto-trigger native LSP completion on keyword typing",
      callback = function()
        lsp_cmp_timer:stop()
        if vim.fn.pumvisible() ~= 0 then
          return
        end
        local ch = vim.v.char
        if not ch or not ch:match("[%w_]") then
          return
        end
        lsp_cmp_timer:start(
          75,
          0,
          vim.schedule_wrap(function()
            if
              vim.api.nvim_get_current_buf() == buf
              and vim.api.nvim_get_mode().mode == "i"
              and vim.fn.pumvisible() == 0
            then
              vim.lsp.completion.get()
            end
          end)
        )
      end,
    })

    vim.api.nvim_create_autocmd("InsertLeave", {
      group = grp,
      buffer = buf,
      desc = "Cancel pending native LSP completion trigger",
      callback = function()
        lsp_cmp_timer:stop()
      end,
    })
  end
end, "Enable native 0.12 LSP completion")

-- Filetypes ==================================================================
vim.filetype.add({
  filename = {
    [".bashrc"] = "bash",
    [".bash_profile"] = "bash",
    [".bash_aliases"] = "bash",
  },
  extension = {
    bashrc = "bash",
  },
})
