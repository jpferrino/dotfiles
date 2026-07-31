local M = {}

-- format_reference(relpath, start_line, end_line) -> "@path" | "@path#L5" | "@path#L5-9"
function M.format_reference(relpath, start_line, end_line)
  if start_line == nil then
    return "@" .. relpath
  end
  if end_line == nil or end_line == start_line then
    return string.format("@%s#L%d", relpath, start_line)
  end
  local lo, hi = start_line, end_line
  if lo > hi then
    lo, hi = hi, lo
  end
  return string.format("@%s#L%d-%d", relpath, lo, hi)
end

local function send_to_herdr(text)
  local ok, agents = pcall(require, "herdr-agents")
  if not ok then
    vim.notify("herdr-bridge: herdr-agents.nvim no está disponible", vim.log.levels.WARN)
    return
  end
  agents.send("claude", text .. " ")
end

local function relative_path()
  return vim.fn.fnamemodify(vim.fn.expand("%"), ":.")
end

function M.send_selection()
  local start_line = vim.fn.line("v")
  local end_line = vim.fn.line(".")
  send_to_herdr(M.format_reference(relative_path(), start_line, end_line))
end

function M.send_current_line()
  send_to_herdr(M.format_reference(relative_path(), vim.fn.line(".")))
end

function M.send_file()
  send_to_herdr(M.format_reference(relative_path()))
end

return M
