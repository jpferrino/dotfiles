#!/usr/bin/env bash
set -euo pipefail

sudo apt-get update
sudo apt-get install -y ripgrep fd-find fzf wl-clipboard bats

mkdir -p "$HOME/.local/bin"
if ! command -v fd >/dev/null 2>&1; then
  ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"
fi

flatpak install -y flathub org.wezfurlong.wezterm

echo "OK: rg=$(command -v rg), fd=$(command -v fd), fzf=$(command -v fzf), bats=$(command -v bats), wl-copy=$(command -v wl-copy)"
