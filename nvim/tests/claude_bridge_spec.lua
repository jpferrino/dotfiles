-- nvim/tests/claude_bridge_spec.lua
-- Run from nvim/: nvim --headless -u NONE -c "set rtp+=." -c "luafile tests/claude_bridge_spec.lua"

local M = dofile(vim.fn.getcwd() .. "/lua/user/claude-bridge.lua")

local failures = 0

local function check(name, got, want)
  if got ~= want then
    print(string.format("FAIL %s: got %q want %q", name, got, want))
    failures = failures + 1
  end
end

check("file only", M.format_reference("src/foo.ts"), "@src/foo.ts")
check("single line", M.format_reference("src/foo.ts", 10), "@src/foo.ts#L10")
check("same start/end", M.format_reference("src/foo.ts", 10, 10), "@src/foo.ts#L10")
check("range", M.format_reference("src/foo.ts", 10, 20), "@src/foo.ts#L10-20")
check("reversed range", M.format_reference("src/foo.ts", 20, 10), "@src/foo.ts#L10-20")

if failures > 0 then
  print(string.format("FALLÓ: %d check(s)", failures))
  os.exit(1)
end
print("OK: todos los tests de claude-bridge pasaron")
os.exit(0)
