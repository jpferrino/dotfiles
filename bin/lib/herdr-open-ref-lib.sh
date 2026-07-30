#!/usr/bin/env bash
# Pure helper for herdr-open-ref: splits "path[:line]" text into two
# lines, FILE and LINE (LINE empty when no line number is present).

parse_file_ref() {
  local raw="$1"
  raw="$(printf '%s' "$raw" | tr -d '\n')"
  raw="$(printf '%s' "$raw" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"

  if [[ "$raw" =~ ^(.+):([0-9]+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
    printf '%s\n' "${BASH_REMATCH[2]}"
  else
    printf '%s\n' "$raw"
  fi
}
