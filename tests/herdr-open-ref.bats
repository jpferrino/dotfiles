#!/usr/bin/env bats

setup() {
  FAKE_BIN="$(mktemp -d)"
  NVIM_LOG="$(mktemp)"
  CLIP_CONTENT="$(mktemp)"

  cat > "$FAKE_BIN/nvim" <<EOF
#!/usr/bin/env bash
echo "\$@" >> "$NVIM_LOG"
EOF
  chmod +x "$FAKE_BIN/nvim"

  cat > "$FAKE_BIN/wl-paste" <<EOF
#!/usr/bin/env bash
cat "$CLIP_CONTENT"
EOF
  chmod +x "$FAKE_BIN/wl-paste"
}

teardown() {
  rm -rf "$FAKE_BIN" "$NVIM_LOG" "$CLIP_CONTENT"
}

@test "abre nvim en la línea correcta cuando el portapapeles trae archivo:línea" {
  printf 'src/foo.ts:42' > "$CLIP_CONTENT"
  PATH="$FAKE_BIN:$PATH" "$BATS_TEST_DIRNAME/../bin/herdr-open-ref"

  run cat "$NVIM_LOG"
  [ "$output" = "+42 -- src/foo.ts" ]
}

@test "abre nvim sin +línea cuando el portapapeles solo trae el archivo" {
  printf 'src/foo.ts' > "$CLIP_CONTENT"
  PATH="$FAKE_BIN:$PATH" "$BATS_TEST_DIRNAME/../bin/herdr-open-ref"

  run cat "$NVIM_LOG"
  [ "$output" = "-- src/foo.ts" ]
}

@test "un portapapeles que empieza con + llega como argumento después de --" {
  printf '+!touch /tmp/PWNED' > "$CLIP_CONTENT"
  PATH="$FAKE_BIN:$PATH" "$BATS_TEST_DIRNAME/../bin/herdr-open-ref"

  run cat "$NVIM_LOG"
  [ "$output" = "-- +!touch /tmp/PWNED" ]
}

@test "un portapapeles que empieza con - llega como argumento después de --" {
  printf -- '-c !touch /tmp/PWNED:12' > "$CLIP_CONTENT"
  PATH="$FAKE_BIN:$PATH" "$BATS_TEST_DIRNAME/../bin/herdr-open-ref"

  run cat "$NVIM_LOG"
  [ "$output" = "+12 -- -c !touch /tmp/PWNED" ]
}

@test "falla con mensaje claro cuando el portapapeles está vacío" {
  : > "$CLIP_CONTENT"
  run env PATH="$FAKE_BIN:$PATH" "$BATS_TEST_DIRNAME/../bin/herdr-open-ref"

  [ "$status" -eq 1 ]
  [[ "$output" == *"portapapeles vacío"* ]]
  [ ! -s "$NVIM_LOG" ]
}

@test "encuentra su lib cuando se lo invoca a través de un symlink" {
  local link_dir
  link_dir="$(mktemp -d)"
  ln -s "$BATS_TEST_DIRNAME/../bin/herdr-open-ref" "$link_dir/herdr-open-ref"

  printf 'src/foo.ts:42' > "$CLIP_CONTENT"
  run env PATH="$FAKE_BIN:$PATH" "$link_dir/herdr-open-ref"

  [ "$status" -eq 0 ]
  [[ "$output" != *"No such file or directory"* ]]

  run cat "$NVIM_LOG"
  [ "$output" = "+42 -- src/foo.ts" ]

  rm -rf "$link_dir"
}
