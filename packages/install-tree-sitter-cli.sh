#!/usr/bin/env bash
set -euo pipefail

LATEST_JSON="$(curl -fsSL https://api.github.com/repos/tree-sitter/tree-sitter/releases/latest)"
ASSET_URL="$(printf '%s' "$LATEST_JSON" \
  | grep -o '"browser_download_url": *"[^"]*tree-sitter-linux-x64\.gz"' \
  | sed -E 's/.*"(https[^"]+)"/\1/')"

if [ -z "$ASSET_URL" ]; then
  echo "No encontré el asset tree-sitter-linux-x64.gz en el último release." >&2
  echo "Revisá manualmente: https://github.com/tree-sitter/tree-sitter/releases/latest" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

curl -fsSL -o "$TMP_DIR/tree-sitter.gz" "$ASSET_URL"
mkdir -p "$HOME/.local/bin"
gunzip -c "$TMP_DIR/tree-sitter.gz" > "$HOME/.local/bin/tree-sitter"
chmod +x "$HOME/.local/bin/tree-sitter"

echo "Instalado: $("$HOME/.local/bin/tree-sitter" --version)"
