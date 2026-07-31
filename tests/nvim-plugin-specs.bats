#!/usr/bin/env bats

@test "herdr-splits.lua no tiene errores de sintaxis Lua" {
  run nvim --headless -u NONE -c "luafile $BATS_TEST_DIRNAME/../nvim/lua/user/plugins/herdr-splits.lua" -c "qa!"
  [ "$status" -eq 0 ]
  [[ "$output" != *"Error"* ]]
}

@test "herdr-agents.lua no tiene errores de sintaxis Lua" {
  run nvim --headless -u NONE -c "luafile $BATS_TEST_DIRNAME/../nvim/lua/user/plugins/herdr-agents.lua" -c "qa!"
  [ "$status" -eq 0 ]
  [[ "$output" != *"Error"* ]]
}
