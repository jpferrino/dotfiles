#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/os.sh"
require_supported_platform

# macOS descubre las fuentes solo desde ~/Library/Fonts y no tiene fontconfig,
# así que no hay fc-cache que correr; en Linux sí hace falta refrescar el cache.
if [ "$(os_name)" = "macos" ]; then
  FONT_DIR="$HOME/Library/Fonts/JetBrainsMonoNerdFont"
else
  FONT_DIR="$HOME/.local/share/fonts/JetBrainsMonoNerdFont"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "$FONT_DIR"
curl -fsSL -o "$TMP_DIR/JetBrainsMono.zip" \
  "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip"
unzip -oq "$TMP_DIR/JetBrainsMono.zip" -d "$FONT_DIR"

if [ "$(os_name)" = "linux" ]; then
  fc-cache -f "$FONT_DIR" >/dev/null
fi

echo "Fuentes instaladas en $FONT_DIR"
