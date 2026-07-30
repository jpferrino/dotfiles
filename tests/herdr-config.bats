#!/usr/bin/env bats

@test "herdr/config.toml es TOML válido" {
  run python3 -c "import tomllib; tomllib.load(open('$BATS_TEST_DIRNAME/../herdr/config.toml', 'rb'))"
  [ "$status" -eq 0 ]
}

@test "herdr/config.toml define theme catppuccin" {
  run python3 -c "
import tomllib
cfg = tomllib.load(open('$BATS_TEST_DIRNAME/../herdr/config.toml', 'rb'))
assert cfg['theme']['name'] == 'catppuccin'
"
  [ "$status" -eq 0 ]
}
