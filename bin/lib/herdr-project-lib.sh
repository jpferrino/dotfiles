#!/usr/bin/env bash
# Pure/testable helper functions for herdr-worktree-launch.
# is_git_repo shells out to git only — no network, no herdr, no prompts.

slugify() {
  local raw="$1"
  printf '%s' "$raw" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'
}

sanitize_label() {
  local raw="$1"
  printf '%s' "$raw" | tr -s '[:space:]' '-' | tr -d '.:'
}

default_session_name() {
  local dir="$1" branch="${2:-}"
  local base
  base="$(basename "$dir")"
  if [ -n "$branch" ]; then
    sanitize_label "${base}-${branch}"
  else
    sanitize_label "$base"
  fi
}

is_git_repo() {
  git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1
}

# resolve_worktree_launch <worktree_mode Sí|No> <branch_choice> <session_label>
# Prints 3 lines: MODE (worktree|checkout|none), CHECKOUT_BRANCH (may be
# empty), HERDR_ARGS (joined with \x1f — args to append after
# `herdr worktree create` when MODE=worktree, or after
# `herdr workspace create` when MODE is checkout or none).
resolve_worktree_launch() {
  local worktree_mode="$1" branch_choice="$2" session_label="$3"

  local mode="none"
  local checkout_branch=""
  local herdr_args=(--label "$session_label")

  if [ "$worktree_mode" = "Sí" ]; then
    mode="worktree"
    herdr_args=(--branch "$branch_choice" --label "$session_label")
  elif [ -n "$branch_choice" ]; then
    mode="checkout"
    checkout_branch="$branch_choice"
  fi

  printf '%s\n' "$mode"
  printf '%s\n' "$checkout_branch"
  printf '%s\x1f' "${herdr_args[@]}"
  printf '\n'
}
