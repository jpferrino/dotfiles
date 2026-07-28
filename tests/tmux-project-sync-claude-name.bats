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

@test "no-ops on the second run when the title contains a dot" {
  # tmux normalizes '.' and ':' to '_' in session names, so a raw title never
  # equals the session name it produced. Without normalizing before comparing,
  # the script re-renames on every status-interval tick.
  tmux set-option -p -t "${SESSION}:1.1" @role claude
  tmux select-pane -t "${SESSION}:1.1" -T "aical v2.0"

  run "$BATS_TEST_DIRNAME/../bin/tmux-project-sync-claude-name" "$SESSION"
  [ "$status" -eq 0 ]

  SESSION="aical v2_0"
  run tmux display-message -p -t "$SESSION" '#{session_name}'
  [ "$output" = "aical v2_0" ]

  # Second run must exit early without calling rename-session. Assert with
  # [[ ]] rather than `! grep`: a `!`-negated command is exempt from set -e,
  # so it would never fail the test.
  run bash -x "$BATS_TEST_DIRNAME/../bin/tmux-project-sync-claude-name" "$SESSION"
  [ "$status" -eq 0 ]
  [[ "$output" != *"rename-session"* ]]

  run tmux display-message -p -t "$SESSION" '#{session_name}'
  [ "$output" = "aical v2_0" ]
}

@test "no-ops when no pane has @role=claude" {
  run "$BATS_TEST_DIRNAME/../bin/tmux-project-sync-claude-name" "$SESSION"
  [ "$status" -eq 0 ]

  run tmux display-message -p -t "$SESSION" '#{session_name}'
  [ "$output" = "$SESSION" ]
}
