local M = {}

local api = vim.api

local shell_state = { buf = nil, win = nil }
local lg_state = { buf = nil, win = nil }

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

--- Toggle a centered floating LazyGit window anchored to the active Git root.
function M.toggle_lazygit()
  if lg_state.win and api.nvim_win_is_valid(lg_state.win) then
    api.nvim_win_close(lg_state.win, true)
    lg_state.win = nil
    return
  end
  if vim.fn.executable("lazygit") == 0 then
    vim.notify("LazyGit executable not found in PATH", vim.log.levels.ERROR)
    return
  end

  local ok_gr, git_review = pcall(require, "utils.git_review")
  local cwd = (ok_gr and git_review.git_root()) or vim.fs.root(0, { ".git" }) or vim.fn.getcwd()

  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  local win = api.nvim_open_win(buf, true, float_cfg(0.92, 0.90, "LazyGit — " .. vim.fs.basename(cwd)))
  lg_state = { buf = buf, win = win }

  vim.fn.jobstart({ "lazygit" }, {
    term = true,
    cwd = cwd,
    on_exit = function()
      vim.schedule(function()
        if lg_state.win and api.nvim_win_is_valid(lg_state.win) then
          pcall(api.nvim_win_close, lg_state.win, true)
        end
        lg_state = { buf = nil, win = nil }
        vim.cmd("silent! checktime")
        if ok_gr and git_review.is_active() then
          git_review.refresh()
        end
      end)
    end,
  })
  vim.cmd.startinsert()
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
