#!/usr/bin/env bats

check_toml_key() {
  local file="$1" key="$2" expected="$3"
  python3 -c "
import tomllib
cfg = tomllib.load(open('$file', 'rb'))
assert cfg['$key'] == '$expected', cfg['$key']
"
}

@test "herdr-plus/projects/aical.toml es TOML válido con name correcto" {
  run check_toml_key "$BATS_TEST_DIRNAME/../herdr-plus/projects/aical.toml" name aical
  [ "$status" -eq 0 ]
}

@test "herdr-plus/projects/dotfiles.toml es TOML válido con name correcto" {
  run check_toml_key "$BATS_TEST_DIRNAME/../herdr-plus/projects/dotfiles.toml" name dotfiles
  [ "$status" -eq 0 ]
}

@test "herdr-plus/worktrees/aical.toml matchea el repo aical" {
  run check_toml_key "$BATS_TEST_DIRNAME/../herdr-plus/worktrees/aical.toml" repo aical
  [ "$status" -eq 0 ]
}

@test "herdr-plus/worktrees/dotfiles.toml matchea el repo dotfiles" {
  run check_toml_key "$BATS_TEST_DIRNAME/../herdr-plus/worktrees/dotfiles.toml" repo dotfiles
  [ "$status" -eq 0 ]
}
