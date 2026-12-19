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

-- Auto-reload backup for external edits (Sidekick also watches buffers via uv.new_fs_event)
Config.new_autocmd({ "FocusGained", "TermClose", "TermLeave", "BufEnter" }, "*", function()
  if vim.o.buftype ~= "nofile" and vim.fn.getcmdwintype() == "" then
    vim.cmd("silent! checktime")
  end
end, "Check external file modifications")

-- Native cmdline autocompletion popup (`:`, `/`, `?`)
Config.new_autocmd("CmdlineChanged", { ":", "/", "?" }, function()
  vim.fn.wildtrigger()
end, "Trigger native cmdline autocompletion")

-- Native LSP completion on LspAttach (server autotrigger + debounced keyword typing)
local lsp_cmp_timers = {}

Config.new_autocmd("LspAttach", "*", function(ev)
  local client = vim.lsp.get_client_by_id(ev.data.client_id)
  if not client or not client:supports_method("textDocument/completion") then
    return
  end

  local buf = ev.buf
  -- Disable word-based `autocomplete` on LSP buffers so member access isn't
  -- cluttered by buffer words; trigger LSP on server triggerCharacters AND
  -- debounced keyword typing via `vim.lsp.completion.get()`.
  vim.bo[buf].autocomplete = false
  vim.lsp.completion.enable(true, client.id, buf, { autotrigger = true })

  local grp = vim.api.nvim_create_augroup("native_lsp_autotrigger_" .. buf, { clear = true })
  local timer = lsp_cmp_timers[buf]
  if not timer then
    timer = vim.uv.new_timer()
    lsp_cmp_timers[buf] = timer
  end

  vim.api.nvim_create_autocmd("InsertCharPre", {
    group = grp,
    buffer = buf,
    desc = "Auto-trigger native LSP completion on keyword typing",
    callback = function()
      timer:stop()
      if vim.fn.pumvisible() ~= 0 then
        return
      end
      local ch = vim.v.char
      if not ch or not ch:match("[%w_]") then
        return
      end
      timer:start(
        75,
        0,
        vim.schedule_wrap(function()
          if
            vim.api.nvim_buf_is_valid(buf)
            and vim.api.nvim_get_current_buf() == buf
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
      timer:stop()
    end,
  })
end, "Enable native LSP completion")

Config.new_autocmd("LspDetach", "*", function(ev)
  -- Another completion-capable client may still be attached to this buffer.
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = ev.buf })) do
    if client.id ~= ev.data.client_id and client:supports_method("textDocument/completion") then
      return
    end
  end

  local timer = lsp_cmp_timers[ev.buf]
  if timer then
    timer:stop()
    timer:close()
    lsp_cmp_timers[ev.buf] = nil
  end
  pcall(vim.api.nvim_del_augroup_by_name, "native_lsp_autotrigger_" .. ev.buf)
end, "Cleanup native LSP completion trigger")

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
