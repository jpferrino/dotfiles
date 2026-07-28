#!/usr/bin/env bash
# Pure/testable helper functions for tmux-project.
# is_git_repo and native_worktree_path shell out to git/printf only —
# no network, no tmux, no interactive prompts.

sanitize_session_name() {
  local raw="$1"
  printf '%s' "$raw" | tr -s '[:space:]' '-' | tr -d '.:'
}

slugify() {
  local raw="$1"
  printf '%s' "$raw" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'
}

default_session_name() {
  local dir="$1" branch="${2:-}"
  local base
  base="$(basename "$dir")"
  if [ -n "$branch" ]; then
    sanitize_session_name "${base}-${branch}"
  else
    sanitize_session_name "$base"
  fi
}

is_git_repo() {
  git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1
}

native_worktree_path() {
  local repo_root="$1" name="$2"
  printf '%s/.claude/worktrees/%s' "$repo_root" "$name"
}
