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

# Imprime el contenido del portapapeles con la herramienta que exista.
# El orden importa: wl-paste primero porque en Linux/Wayland es el caso real
# y porque los tests inyectan un wl-paste falso en el PATH corran donde corran.
# pbpaste sólo existe en macOS; xclip/xsel cubren X11.
clipboard_paste() {
  local tool
  for tool in wl-paste pbpaste xclip xsel; do
    if command -v "$tool" >/dev/null 2>&1; then
      case "$tool" in
        xclip) "$tool" -selection clipboard -o ;;
        xsel) "$tool" --clipboard --output ;;
        *) "$tool" ;;
      esac
      return 0
    fi
  done

  echo "No encontré cómo leer el portapapeles (probé wl-paste, pbpaste, xclip, xsel)." >&2
  return 1
}
