#!/usr/bin/env bats

setup() {
  source "$BATS_TEST_DIRNAME/../bin/lib/tmux-project-lib.sh"
}

@test "sanitize_session_name strips dots and colons" {
  result="$(sanitize_session_name "my.repo:name")"
  [ "$result" = "myreponame" ]
}

@test "sanitize_session_name collapses whitespace to dashes" {
  result="$(sanitize_session_name "my repo   name")"
  [ "$result" = "my-repo-name" ]
}

@test "slugify lowercases and dashes non-alnum" {
  result="$(slugify "Feature/Auth Refactor!")"
  [ "$result" = "feature-auth-refactor" ]
}

@test "slugify trims leading and trailing dashes" {
  result="$(slugify "--Weird--")"
  [ "$result" = "weird" ]
}

@test "default_session_name uses dir basename when no branch given" {
  result="$(default_session_name "/home/juanpablo/Projects/aical")"
  [ "$result" = "aical" ]
}

@test "default_session_name appends sanitized branch suffix" {
  result="$(default_session_name "/home/juanpablo/Projects/aical" "feature.x")"
  [ "$result" = "aical-featurex" ]
}

@test "is_git_repo returns success for a real git repo" {
  tmp="$(mktemp -d)"
  git init -q "$tmp"
  run is_git_repo "$tmp"
  [ "$status" -eq 0 ]
  rm -rf "$tmp"
}

@test "is_git_repo returns failure for a plain directory" {
  tmp="$(mktemp -d)"
  run is_git_repo "$tmp"
  [ "$status" -ne 0 ]
  rm -rf "$tmp"
}

@test "native_worktree_path builds the .claude/worktrees path" {
  result="$(native_worktree_path "/repo" "feature-x")"
  [ "$result" = "/repo/.claude/worktrees/feature-x" ]
}
