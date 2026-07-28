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

# NOTE: the distribution goes in ~/.local/opt/nvim, NOT ~/.local/share/nvim —
# that second path is vim.fn.stdpath("data"), where neovim keeps lazy/ (plugins),
# mason/ (LSP servers) and site/. Extracting here with an rm -rf would wipe them
# on every re-run.
NVIM_DIST="$HOME/.local/opt/nvim"
rm -rf "$NVIM_DIST"
mkdir -p "$NVIM_DIST"
tar -xzf "$TMP_DIR/nvim.tar.gz" -C "$NVIM_DIST" --strip-components=1

mkdir -p "$HOME/.local/bin"
ln -sf "$NVIM_DIST/bin/nvim" "$HOME/.local/bin/nvim"

echo "Instalado: $("$HOME/.local/bin/nvim" --version | head -1)"
