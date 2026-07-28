#!/usr/bin/env bats

setup() {
  SESSION="$(basename "$(mktemp -u /tmp/tpsyncXXXXXX)")"
  tmux new-session -d -s "$SESSION"
}

teardown() {
  tmux kill-session -t "$SESSION" 2>/dev/null || true
}

@test "renames the session to match the @role=claude pane's title" {
  tmux set-option -p -t "${SESSION}:1.1" @role claude
  tmux select-pane -t "${SESSION}:1.1" -T "renamed-by-sync"

  run "$BATS_TEST_DIRNAME/../bin/tmux-project-sync-claude-name" "$SESSION"
  [ "$status" -eq 0 ]

  run tmux display-message -p -t renamed-by-sync '#{session_name}'
  [ "$output" = "renamed-by-sync" ]
  SESSION="renamed-by-sync"
}

@test "no-ops when the title already matches the session name" {
  tmux set-option -p -t "${SESSION}:1.1" @role claude
  tmux select-pane -t "${SESSION}:1.1" -T "$SESSION"

  run "$BATS_TEST_DIRNAME/../bin/tmux-project-sync-claude-name" "$SESSION"
  [ "$status" -eq 0 ]

  run tmux display-message -p -t "$SESSION" '#{session_name}'
  [ "$output" = "$SESSION" ]
}

@test "no-ops when no pane has @role=claude" {
  run "$BATS_TEST_DIRNAME/../bin/tmux-project-sync-claude-name" "$SESSION"
  [ "$status" -eq 0 ]

  run tmux display-message -p -t "$SESSION" '#{session_name}'
  [ "$output" = "$SESSION" ]
}
