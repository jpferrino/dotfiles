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

# resolve_launch_plan <is_git 0|1> <repo_root> <target_dir> <branch_mode> \
#                      <chosen_branch> <worktree_mode Sí|No> <session_label>
# Prints 3 lines: LAUNCH_DIR, WAIT_DIR (may be empty), CLAUDE_ARGS (joined
# with \x1f so callers can split reliably even if an arg has spaces).
resolve_launch_plan() {
  local is_git="$1" repo_root="$2" target_dir="$3" branch_mode="$4" \
        chosen_branch="$5" worktree_mode="$6" session_label="$7"

  local launch_dir="$target_dir"
  local wait_dir=""
  local claude_args=(-n "$session_label")

  if [ "$is_git" -eq 1 ]; then
    case "$branch_mode" in
      "Rama nueva")
        # Defensively re-slugify here too (not just at the caller) so this
        # function's own contract holds regardless of caller discipline —
        # WAIT_DIR ends up single-quoted into a tmux send-keys string in
        # launch_layout, so keeping it alnum+dash-only end-to-end matters.
        local safe_branch
        safe_branch="$(slugify "$chosen_branch")"
        if [ "$worktree_mode" = "Sí" ]; then
          claude_args+=(--worktree "$safe_branch")
          launch_dir="$repo_root"
          wait_dir="$(native_worktree_path "$repo_root" "$safe_branch")"
        fi
        ;;
      "Rama existente")
        if [ "$worktree_mode" = "Sí" ]; then
          launch_dir="$(native_worktree_path "$repo_root" "$(slugify "$chosen_branch")")"
        else
          launch_dir="$repo_root"
        fi
        ;;
    esac
  fi

  printf '%s\n' "$launch_dir"
  printf '%s\n' "$wait_dir"
  printf '%s\x1f' "${claude_args[@]}"
  printf '\n'
}
