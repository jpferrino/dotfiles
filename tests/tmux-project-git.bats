#!/usr/bin/env bats

setup() {
  FAKE_BIN="$(mktemp -d)"
  CLAUDE_LOG="$(mktemp)"
  FZF_QUEUE="$(mktemp)"

  cat > "$FAKE_BIN/claude" <<EOF
#!/usr/bin/env bash
echo "\$@" > "$CLAUDE_LOG"
sleep 300
EOF
  chmod +x "$FAKE_BIN/claude"

  cat > "$FAKE_BIN/nvim" <<'EOF'
#!/usr/bin/env bash
sleep 300
EOF
  chmod +x "$FAKE_BIN/nvim"

  # fzf normally reads its candidate list from stdin but its interactive
  # picker needs a real TTY, which bats doesn't provide. This shim keeps
  # the candidate-list contract (drains stdin) but returns answers from a
  # queue file instead of prompting — one line consumed per invocation, in
  # the same order bin/tmux-project calls fzf (branch mode, then chosen
  # branch, then worktree mode).
  cat > "$FAKE_BIN/fzf" <<EOF
#!/usr/bin/env bash
cat >/dev/null
head -n1 "$FZF_QUEUE"
sed -i '1d' "$FZF_QUEUE"
EOF
  chmod +x "$FAKE_BIN/fzf"

  # Custom template (no dots), same reasoning as tmux-project-plain.bats.
  # These tests only exercise "Rama existente" paths (never --worktree via
  # the native flag), so the fake claude never needs to simulate worktree
  # creation — that path is covered by the manual checklist in Task 16.
  REPO_DIR="$(mktemp -d /tmp/tpgitXXXXXX)"
  git -C "$REPO_DIR" init -q
  git -C "$REPO_DIR" config user.email test@example.com
  git -C "$REPO_DIR" config user.name test
  git -C "$REPO_DIR" commit -q --allow-empty -m "initial"
  git -C "$REPO_DIR" checkout -q -b feature-existing
  git -C "$REPO_DIR" commit -q --allow-empty -m "work on feature-existing"
  git -C "$REPO_DIR" checkout -q master 2>/dev/null || git -C "$REPO_DIR" checkout -q main

  SESSION="$(basename "$REPO_DIR")"
}

teardown() {
  tmux kill-session -t "$SESSION" 2>/dev/null || true
  rm -rf "$FAKE_BIN" "$REPO_DIR" "$CLAUDE_LOG" "$FZF_QUEUE"
}

@test "rama existente sin worktree hace checkout real en el repo" {
  printf 'Rama existente\nfeature-existing\nNo\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" TMUX_PROJECT_NO_ATTACH=1 \
    bash -c "echo '' | '$BATS_TEST_DIRNAME/../bin/tmux-project' '$REPO_DIR'"

  run git -C "$REPO_DIR" branch --show-current
  [ "$output" = "feature-existing" ]
}

@test "rama existente con worktree crea un worktree real en .claude/worktrees" {
  printf 'Rama existente\nfeature-existing\nSí\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" TMUX_PROJECT_NO_ATTACH=1 \
    bash -c "echo '' | '$BATS_TEST_DIRNAME/../bin/tmux-project' '$REPO_DIR'"

  [ -d "$REPO_DIR/.claude/worktrees/feature-existing" ]
  run git -C "$REPO_DIR/.claude/worktrees/feature-existing" branch --show-current
  [ "$output" = "feature-existing" ]
}

@test "rama nueva sin worktree crea la rama real en el repo principal" {
  # Unlike "Rama existente", the new branch's name comes from a `read -r -p`
  # prompt (real stdin), not fzf — only BRANCH_MODE and WORKTREE_MODE go
  # through the fzf queue here.
  printf 'Rama nueva\nNo\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" TMUX_PROJECT_NO_ATTACH=1 \
    bash -c "printf '\nbrand-new-feature\n' | '$BATS_TEST_DIRNAME/../bin/tmux-project' '$REPO_DIR'"

  run git -C "$REPO_DIR" branch --show-current
  [ "$output" = "brand-new-feature" ]
}
