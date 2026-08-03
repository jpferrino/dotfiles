#!/usr/bin/env bats

setup() {
  source "$BATS_TEST_DIRNAME/../bin/lib/herdr-open-ref-lib.sh"
}

# `mapfile` no existe en el bash 3.2 que trae macOS, así que los tests leen la
# salida con read igual que lo hace bin/herdr-open-ref.
read_lines() {
  lines=()
  local line
  while IFS= read -r line; do
    lines+=("$line")
  done
}

@test "parse_file_ref separa archivo y línea" {
  read_lines < <(parse_file_ref "src/foo.ts:42")
  [ "${lines[0]}" = "src/foo.ts" ]
  [ "${lines[1]}" = "42" ]
}

@test "parse_file_ref sin línea deja LINE vacío" {
  read_lines < <(parse_file_ref "src/foo.ts")
  [ "${lines[0]}" = "src/foo.ts" ]
  [ "${#lines[@]}" -eq 1 ]
}

@test "parse_file_ref recorta espacios y newline del portapapeles" {
  read_lines < <(parse_file_ref "  src/foo.ts:7
")
  [ "${lines[0]}" = "src/foo.ts" ]
  [ "${lines[1]}" = "7" ]
}

@test "clipboard_paste usa la primera herramienta disponible en el PATH" {
  local fake_bin
  fake_bin="$(mktemp -d)"
  printf '#!/usr/bin/env bash\necho desde-wl-paste\n' > "$fake_bin/wl-paste"
  chmod +x "$fake_bin/wl-paste"

  run env PATH="$fake_bin:$PATH" bash -c \
    "source '$BATS_TEST_DIRNAME/../bin/lib/herdr-open-ref-lib.sh'; clipboard_paste"

  [ "$status" -eq 0 ]
  [ "$output" = "desde-wl-paste" ]

  rm -rf "$fake_bin"
}

@test "clipboard_paste falla con mensaje claro si no hay ninguna herramienta" {
  local empty_bin
  empty_bin="$(mktemp -d)"

  # Se invoca bash por ruta absoluta: con el PATH vacío ni el propio intérprete
  # sería encontrable y el test fallaría con 127 en vez de probar nada.
  run env PATH="$empty_bin" "$BASH" -c \
    "source '$BATS_TEST_DIRNAME/../bin/lib/herdr-open-ref-lib.sh'; clipboard_paste"

  [ "$status" -eq 1 ]
  [[ "$output" == *"No encontré cómo leer el portapapeles"* ]]

  rm -rf "$empty_bin"
}
