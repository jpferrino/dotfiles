#!/usr/bin/env bats

setup() {
  FAKE_BIN="$(mktemp -d)"
  CLAUDE_LOG="$(mktemp)"
  cat > "$FAKE_BIN/claude" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" > "$CLAUDE_LOG"
sleep 300
EOF
  chmod +x "$FAKE_BIN/claude"

  cat > "$FAKE_BIN/nvim" <<'EOF'
#!/usr/bin/env bash
sleep 300
EOF
  chmod +x "$FAKE_BIN/nvim"

  # Custom template (no dots) so the raw basename already matches what
  # sanitize_session_name would produce — mktemp's default template
  # includes a literal "." that sanitize_session_name would strip.
  TEST_DIR="$(mktemp -d /tmp/tpplainXXXXXX)"
  SESSION="$(basename "$TEST_DIR")"
}

teardown() {
  tmux kill-session -t "$SESSION" 2>/dev/null || true
  rm -rf "$FAKE_BIN" "$TEST_DIR" "$CLAUDE_LOG"
}

@test "tmux-project on a plain (non-git) directory builds a 3-pane session" {
  PATH="$FAKE_BIN:$PATH" TMUX_PROJECT_NO_ATTACH=1 \
    bash -c "echo '' | '$BATS_TEST_DIRNAME/../bin/tmux-project' '$TEST_DIR'"

  run tmux has-session -t "$SESSION"
  [ "$status" -eq 0 ]

  pane_count="$(tmux list-panes -t "$SESSION" | wc -l)"
  [ "$pane_count" -eq 3 ]

  role="$(tmux show-options -p -t "${SESSION}:1.1" -v @role)"
  [ "$role" = "claude" ]

  run grep -- "-n $SESSION" "$CLAUDE_LOG"
  [ "$status" -eq 0 ]
}
