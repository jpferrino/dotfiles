#!/usr/bin/env bash
set -euo pipefail

FONT_DIR="$HOME/.local/share/fonts/JetBrainsMonoNerdFont"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "$FONT_DIR"
curl -fsSL -o "$TMP_DIR/JetBrainsMono.zip" \
  "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip"
unzip -oq "$TMP_DIR/JetBrainsMono.zip" -d "$FONT_DIR"
fc-cache -f "$FONT_DIR" >/dev/null

echo "Fuentes instaladas en $FONT_DIR"
