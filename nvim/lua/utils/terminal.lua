local M = {}

local api = vim.api

local shell_state = { buf = nil, win = nil }

local function float_cfg(width_ratio, height_ratio, title)
  local w = math.floor(vim.o.columns * width_ratio)
  local h = math.floor(vim.o.lines * height_ratio)
  return {
    relative = "editor",
    width = w,
    height = h,
    row = math.floor((vim.o.lines - h) / 2),
    col = math.floor((vim.o.columns - w) / 2),
    style = "minimal",
    border = "rounded",
    title = title and (" " .. title .. " ") or nil,
    title_pos = title and "center" or nil,
  }
end

--- Toggle a persistent floating shell terminal (`<C-/>`).
function M.toggle_terminal()
  if shell_state.win and api.nvim_win_is_valid(shell_state.win) then
    api.nvim_win_close(shell_state.win, true)
    shell_state.win = nil
    return
  end

  local need_job = not (shell_state.buf and api.nvim_buf_is_valid(shell_state.buf))
  if need_job then
    shell_state.buf = api.nvim_create_buf(false, true)
    vim.bo[shell_state.buf].bufhidden = "hide"
    vim.bo[shell_state.buf].swapfile = false
  end

  shell_state.win = api.nvim_open_win(shell_state.buf, true, float_cfg(0.84, 0.80, "Terminal"))
  if need_job then
    vim.fn.jobstart({ vim.o.shell }, {
      term = true,
      cwd = vim.fn.getcwd(),
      on_exit = function()
        vim.schedule(function()
          if shell_state.win and api.nvim_win_is_valid(shell_state.win) then
            pcall(api.nvim_win_close, shell_state.win, true)
          end
          shell_state = { buf = nil, win = nil }
        end)
      end,
    })
  end
  vim.cmd.startinsert()
end

return M
