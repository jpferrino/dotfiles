#!/usr/bin/env bats

setup() {
  FAKE_BIN="$(mktemp -d)"
  HERDR_LOG="$(mktemp)"
  FZF_QUEUE="$(mktemp)"

  cat > "$FAKE_BIN/herdr" <<EOF
#!/usr/bin/env bash
echo "\$@" >> "$HERDR_LOG"
EOF
  chmod +x "$FAKE_BIN/herdr"

  # Same fzf shim contract as the old tmux-project tests: drains stdin,
  # returns one queued answer per invocation.
  cat > "$FAKE_BIN/fzf" <<EOF
#!/usr/bin/env bash
cat >/dev/null
head -n1 "$FZF_QUEUE"
sed -i '1d' "$FZF_QUEUE"
EOF
  chmod +x "$FAKE_BIN/fzf"

  REPO_DIR="$(mktemp -d /tmp/hwlXXXXXX)"
  git -C "$REPO_DIR" init -q
  git -C "$REPO_DIR" config user.email test@example.com
  git -C "$REPO_DIR" config user.name test
  git -C "$REPO_DIR" commit -q --allow-empty -m "initial"
  git -C "$REPO_DIR" checkout -q -b feature-existing
  git -C "$REPO_DIR" commit -q --allow-empty -m "work on feature-existing"
  git -C "$REPO_DIR" checkout -q master 2>/dev/null || git -C "$REPO_DIR" checkout -q main
}

teardown() {
  rm -rf "$FAKE_BIN" "$REPO_DIR" "$HERDR_LOG" "$FZF_QUEUE"
}

@test "worktree con rama existente llama herdr worktree create con --branch" {
  printf 'Sí\nfeature-existing\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" bash -c "echo '' | '$BATS_TEST_DIRNAME/../bin/herdr-worktree-launch' '$REPO_DIR'"

  run cat "$HERDR_LOG"
  [[ "$output" == *"worktree create"* ]]
  [[ "$output" == *"--cwd $REPO_DIR"* ]]
  [[ "$output" == *"--branch feature-existing"* ]]
}

@test "sin worktree con rama existente hace checkout real y llama workspace create" {
  printf 'No\nfeature-existing\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" bash -c "echo '' | '$BATS_TEST_DIRNAME/../bin/herdr-worktree-launch' '$REPO_DIR'"

  run git -C "$REPO_DIR" branch --show-current
  [ "$output" = "feature-existing" ]

  run cat "$HERDR_LOG"
  [[ "$output" == *"workspace create"* ]]
  [[ "$output" == *"--cwd $REPO_DIR"* ]]
}

@test "sin worktree quedándose en la rama actual no hace checkout" {
  ORIGINAL_BRANCH="$(git -C "$REPO_DIR" branch --show-current)"
  printf 'No\n(quedarme en la rama actual)\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" bash -c "echo '' | '$BATS_TEST_DIRNAME/../bin/herdr-worktree-launch' '$REPO_DIR'"

  run git -C "$REPO_DIR" branch --show-current
  [ "$output" = "$ORIGINAL_BRANCH" ]

  run cat "$HERDR_LOG"
  [[ "$output" == *"workspace create"* ]]
}

@test "encuentra su lib cuando se lo invoca a través de un symlink" {
  local link_dir
  link_dir="$(mktemp -d)"
  ln -s "$BATS_TEST_DIRNAME/../bin/herdr-worktree-launch" "$link_dir/herdr-worktree-launch"

  printf 'Sí\nfeature-existing\n' > "$FZF_QUEUE"
  run env PATH="$FAKE_BIN:$PATH" bash -c "echo '' | '$link_dir/herdr-worktree-launch' '$REPO_DIR'"

  [ "$status" -eq 0 ]
  [[ "$output" != *"No such file or directory"* ]]

  run cat "$HERDR_LOG"
  [[ "$output" == *"worktree create"* ]]
  [[ "$output" == *"--branch feature-existing"* ]]

  rm -rf "$link_dir"
}

@test "aborta sin tocar el repo cuando no hay servidor de herdr" {
  cat > "$FAKE_BIN/herdr" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
  chmod +x "$FAKE_BIN/herdr"

  ORIGINAL_BRANCH="$(git -C "$REPO_DIR" branch --show-current)"
  printf 'No\nfeature-existing\n' > "$FZF_QUEUE"
  run env PATH="$FAKE_BIN:$PATH" bash -c "echo '' | '$BATS_TEST_DIRNAME/../bin/herdr-worktree-launch' '$REPO_DIR'"

  [ "$status" -eq 1 ]
  [[ "$output" == *"No hay un servidor de herdr corriendo."* ]]

  run git -C "$REPO_DIR" branch --show-current
  [ "$output" = "$ORIGINAL_BRANCH" ]
}

@test "worktree con rama nueva pide el nombre y llama herdr worktree create" {
  printf 'Sí\n+ Nueva rama\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" bash -c "printf '\nbrand-new-feature\n' | '$BATS_TEST_DIRNAME/../bin/herdr-worktree-launch' '$REPO_DIR'"

  run cat "$HERDR_LOG"
  [[ "$output" == *"worktree create"* ]]
  [[ "$output" == *"--branch brand-new-feature"* ]]
}
