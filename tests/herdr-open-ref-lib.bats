#!/usr/bin/env bats

setup() {
  source "$BATS_TEST_DIRNAME/../bin/lib/herdr-open-ref-lib.sh"
}

@test "parse_file_ref separa archivo y línea" {
  mapfile -t lines < <(parse_file_ref "src/foo.ts:42")
  [ "${lines[0]}" = "src/foo.ts" ]
  [ "${lines[1]}" = "42" ]
}

@test "parse_file_ref sin línea deja LINE vacío" {
  mapfile -t lines < <(parse_file_ref "src/foo.ts")
  [ "${lines[0]}" = "src/foo.ts" ]
  [ "${#lines[@]}" -eq 1 ]
}

@test "parse_file_ref recorta espacios y newline del portapapeles" {
  mapfile -t lines < <(parse_file_ref "  src/foo.ts:7
")
  [ "${lines[0]}" = "src/foo.ts" ]
  [ "${lines[1]}" = "7" ]
}
