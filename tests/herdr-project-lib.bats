#!/usr/bin/env bats

setup() {
  source "$BATS_TEST_DIRNAME/../bin/lib/herdr-project-lib.sh"
}

# `mapfile` no existe en el bash 3.2 que trae macOS.
read_lines() {
  lines=()
  local line
  while IFS= read -r line; do
    lines+=("$line")
  done
}

@test "slugify lowercases and dashes non-alnum" {
  result="$(slugify "Feature/Auth Refactor!")"
  [ "$result" = "feature-auth-refactor" ]
}

@test "slugify trims leading and trailing dashes" {
  result="$(slugify "--Weird--")"
  [ "$result" = "weird" ]
}

@test "sanitize_label strips dots and colons" {
  result="$(sanitize_label "my.repo:name")"
  [ "$result" = "myreponame" ]
}

@test "sanitize_label collapses whitespace to dashes" {
  result="$(sanitize_label "my repo   name")"
  [ "$result" = "my-repo-name" ]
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

@test "resolve_worktree_launch: worktree Sí arma --branch y --label" {
  run resolve_worktree_launch "Sí" "feature-x" "mi-sesion"
  [ "$status" -eq 0 ]
  read_lines <<< "$output"
  [ "${lines[0]}" = "worktree" ]
  [ "${lines[1]}" = "" ]
  [[ "${lines[2]}" == *"--branch"*"feature-x"*"--label"*"mi-sesion"* ]]
}

@test "resolve_worktree_launch: sin worktree con rama elegida hace checkout" {
  run resolve_worktree_launch "No" "feature-x" "mi-sesion"
  [ "$status" -eq 0 ]
  read_lines <<< "$output"
  [ "${lines[0]}" = "checkout" ]
  [ "${lines[1]}" = "feature-x" ]
  [[ "${lines[2]}" == *"--label"*"mi-sesion"* ]]
  [[ "${lines[2]}" != *"--branch"* ]]
}

@test "resolve_worktree_launch: sin worktree y sin rama elegida no hace nada especial" {
  run resolve_worktree_launch "No" "" "mi-sesion"
  [ "$status" -eq 0 ]
  read_lines <<< "$output"
  [ "${lines[0]}" = "none" ]
  [ "${lines[1]}" = "" ]
  [[ "${lines[2]}" == *"--label"*"mi-sesion"* ]]
}
