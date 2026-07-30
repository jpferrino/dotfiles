#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

link() {
  local src="$1" dest="$2"
  mkdir -p "$(dirname "$dest")"
  if [ -e "$dest" ] && [ ! -L "$dest" ]; then
    mv "$dest" "$dest.backup-$(date +%Y%m%d%H%M%S)"
    echo "Backed up existing $dest"
  fi
  ln -sfn "$src" "$dest"
  echo "Linked $dest -> $src"
}

link "$DOTFILES_DIR/nvim" "$HOME/.config/nvim"
link "$DOTFILES_DIR/wezterm" "$HOME/.config/wezterm"
link "$DOTFILES_DIR/herdr/config.toml" "$HOME/.config/herdr/config.toml"
link "$DOTFILES_DIR/herdr-plus/projects" "$HOME/.config/herdr-plus/projects"
link "$DOTFILES_DIR/herdr-plus/worktrees" "$HOME/.config/herdr-plus/worktrees"
link "$DOTFILES_DIR/bin/herdr-worktree-launch" "$HOME/.local/bin/herdr-worktree-launch"
link "$DOTFILES_DIR/bin/herdr-open-ref" "$HOME/.local/bin/herdr-open-ref"

# --- herdr plugins ---
install_herdr_plugin() {
  local repo="$1"
  herdr plugin install "$repo" --yes
}

install_herdr_plugin "cloudmanic/herdr-plus"
install_herdr_plugin "persiyanov/herdr-reviewr"
install_herdr_plugin "lmilojevicc/herdr-splits.nvim"
install_herdr_plugin "bcihanc/herdr-claude-session-title"
herdr plugin action invoke bcihanc.claude-session-title.install

echo "Listo. Si todavía no corriste packages/install-packages.sh, hacelo ahora."
