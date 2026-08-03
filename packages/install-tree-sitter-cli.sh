#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/os.sh"
require_supported_platform

# Ojo con los nombres: tree-sitter usa x64/arm64, no x86_64 como neovim.
case "$(os_name)-$(os_arch)" in
  linux-x86_64) ASSET="tree-sitter-linux-x64.gz" ;;
  linux-arm64) ASSET="tree-sitter-linux-arm64.gz" ;;
  macos-x86_64) ASSET="tree-sitter-macos-x64.gz" ;;
  macos-arm64) ASSET="tree-sitter-macos-arm64.gz" ;;
esac

ASSET_URL="$(github_latest_asset_url tree-sitter/tree-sitter "$ASSET")"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

curl -fsSL -o "$TMP_DIR/tree-sitter.gz" "$ASSET_URL"
mkdir -p "$HOME/.local/bin"
gunzip -c "$TMP_DIR/tree-sitter.gz" > "$HOME/.local/bin/tree-sitter"
chmod +x "$HOME/.local/bin/tree-sitter"

clear_quarantine "$HOME/.local/bin/tree-sitter"

echo "Instalado: $("$HOME/.local/bin/tree-sitter" --version)"
