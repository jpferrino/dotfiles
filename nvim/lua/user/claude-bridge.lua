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

-- TODO: herdr integration (Task 2+) replaces send_* functions

return M
