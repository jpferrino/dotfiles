#!/usr/bin/env bash
set -euo pipefail

LATEST_JSON="$(curl -fsSL https://api.github.com/repos/neovim/neovim/releases/latest)"
ASSET_URL="$(printf '%s' "$LATEST_JSON" \
  | grep -o '"browser_download_url": *"[^"]*nvim-linux-x86_64\.tar\.gz"' \
  | sed -E 's/.*"(https[^"]+)"/\1/')"

if [ -z "$ASSET_URL" ]; then
  echo "No encontré el asset nvim-linux-x86_64.tar.gz en el último release." >&2
  echo "Revisá manualmente: https://github.com/neovim/neovim/releases/latest" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

curl -fsSL -o "$TMP_DIR/nvim.tar.gz" "$ASSET_URL"

rm -rf "$HOME/.local/share/nvim"
mkdir -p "$HOME/.local/share/nvim"
tar -xzf "$TMP_DIR/nvim.tar.gz" -C "$HOME/.local/share/nvim" --strip-components=1

mkdir -p "$HOME/.local/bin"
ln -sf "$HOME/.local/share/nvim/bin/nvim" "$HOME/.local/bin/nvim"

echo "Instalado: $("$HOME/.local/bin/nvim" --version | head -1)"
