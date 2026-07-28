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

@test "resolve_launch_plan: rama nueva + worktree usa el flag nativo y arma wait_dir" {
  run resolve_launch_plan 1 "/repo" "/repo" "Rama nueva" "feature-x" "Sí" "mi-sesion"
  [ "$status" -eq 0 ]
  mapfile -t lines <<< "$output"
  [ "${lines[0]}" = "/repo" ]
  [ "${lines[1]}" = "/repo/.claude/worktrees/feature-x" ]
  [[ "${lines[2]}" == *"--worktree"*"feature-x"* ]]
}

@test "resolve_launch_plan: rama nueva sin worktree se queda en el repo, sin wait_dir" {
  run resolve_launch_plan 1 "/repo" "/repo" "Rama nueva" "feature-x" "No" "mi-sesion"
  [ "$status" -eq 0 ]
  mapfile -t lines <<< "$output"
  [ "${lines[0]}" = "/repo" ]
  [ "${lines[1]}" = "" ]
}

@test "resolve_launch_plan: rama existente + worktree apunta al path del worktree manual" {
  run resolve_launch_plan 1 "/repo" "/repo" "Rama existente" "bugfix-123" "Sí" "mi-sesion"
  [ "$status" -eq 0 ]
  mapfile -t lines <<< "$output"
  [ "${lines[0]}" = "/repo/.claude/worktrees/bugfix-123" ]
  [ "${lines[1]}" = "" ]
}

@test "resolve_launch_plan: rama existente sin worktree se queda en el repo" {
  run resolve_launch_plan 1 "/repo" "/repo" "Rama existente" "bugfix-123" "No" "mi-sesion"
  [ "$status" -eq 0 ]
  mapfile -t lines <<< "$output"
  [ "${lines[0]}" = "/repo" ]
  [ "${lines[1]}" = "" ]
}

@test "resolve_launch_plan: carpeta sin git ignora rama/worktree" {
  run resolve_launch_plan 0 "" "/home/juanpablo" "" "" "No" "home"
  [ "$status" -eq 0 ]
  mapfile -t lines <<< "$output"
  [ "${lines[0]}" = "/home/juanpablo" ]
  [ "${lines[1]}" = "" ]
}
