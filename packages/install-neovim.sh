#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/os.sh"
require_supported_platform

case "$(os_name)-$(os_arch)" in
  linux-x86_64) ASSET="nvim-linux-x86_64.tar.gz" ;;
  linux-arm64) ASSET="nvim-linux-arm64.tar.gz" ;;
  macos-x86_64) ASSET="nvim-macos-x86_64.tar.gz" ;;
  macos-arm64) ASSET="nvim-macos-arm64.tar.gz" ;;
esac

ASSET_URL="$(github_latest_asset_url neovim/neovim "$ASSET")"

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

clear_quarantine "$NVIM_DIST"

mkdir -p "$HOME/.local/bin"
ln -sf "$NVIM_DIST/bin/nvim" "$HOME/.local/bin/nvim"

echo "Instalado: $("$HOME/.local/bin/nvim" --version | head -1)"
