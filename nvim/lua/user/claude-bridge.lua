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

local function find_claude_pane()
  if vim.env.TMUX == nil then
    return nil, "nvim no está corriendo dentro de tmux"
  end
  local result = vim.system(
    { "tmux", "list-panes", "-F", "#{pane_id} #{@role}" },
    { text = true }
  ):wait()
  if result.code ~= 0 then
    return nil, "no se pudo listar los panes de tmux"
  end
  for line in result.stdout:gmatch("[^\n]+") do
    local pane_id, role = line:match("^(%%%d+) (.*)$")
    if role == "claude" then
      return pane_id, nil
    end
  end
  return nil, "no encontré ningún pane con @role=claude en esta sesión"
end

local function send_to_claude(text)
  local pane_id, err = find_claude_pane()
  if not pane_id then
    vim.notify("claude-bridge: " .. err, vim.log.levels.WARN)
    return
  end
  vim.system({ "tmux", "send-keys", "-l", "-t", pane_id, text .. " " }):wait()
end

local function relative_path()
  return vim.fn.fnamemodify(vim.fn.expand("%"), ":.")
end

function M.send_selection()
  local start_line = vim.fn.line("v")
  local end_line = vim.fn.line(".")
  send_to_claude(M.format_reference(relative_path(), start_line, end_line))
end

function M.send_current_line()
  send_to_claude(M.format_reference(relative_path(), vim.fn.line(".")))
end

function M.send_file()
  send_to_claude(M.format_reference(relative_path()))
end

return M
