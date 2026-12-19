local M = {}

--- Run a Git command and return trimmed stdout on success.
---@param args string[]
---@param cwd? string
local function git(args, cwd)
  local cmd = { "git" }
  vim.list_extend(cmd, args)
  local ok, result = pcall(function()
    return vim.system(cmd, { cwd = cwd, text = true }):wait()
  end)
  if not ok or result.code ~= 0 then
    return nil
  end
  return vim.trim(result.stdout)
end

function M.root()
  return git({ "rev-parse", "--show-toplevel" }) or vim.fs.root(0, { ".git" }) or vim.fn.getcwd()
end

local function ref_exists(ref)
  return git({ "rev-parse", "--verify", "--quiet", ref }) ~= nil
end

--- Resolve the most useful comparison ref for the current branch.
---@return string?
function M.base_ref()
  local upstream = git({ "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{upstream}" })
  if upstream and upstream ~= "" then
    return upstream
  end

  local origin_head = git({ "symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD" })
  if origin_head and origin_head ~= "" then
    return origin_head
  end

  for _, ref in ipairs({ "origin/main", "origin/master", "main", "master" }) do
    if ref_exists(ref) then
      return ref
    end
  end

  if ref_exists("HEAD~1") then
    return "HEAD~1"
  end
  return nil
end

--- Open a Diffview of the current branch against its resolved base ref.
function M.diff_against_base()
  local base = M.base_ref()
  if not base then
    vim.notify("Git: no upstream, remote HEAD, or local base ref found", vim.log.levels.WARN)
    return
  end
  local range = vim.fn.fnameescape(base .. "...HEAD")
  vim.cmd("DiffviewOpen " .. range .. " --imply-local")
end

return M
