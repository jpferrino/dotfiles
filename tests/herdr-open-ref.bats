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
  [ "$output" = "+42 src/foo.ts" ]
}

@test "abre nvim sin +línea cuando el portapapeles solo trae el archivo" {
  printf 'src/foo.ts' > "$CLIP_CONTENT"
  PATH="$FAKE_BIN:$PATH" "$BATS_TEST_DIRNAME/../bin/herdr-open-ref"

  run cat "$NVIM_LOG"
  [ "$output" = "src/foo.ts" ]
}
