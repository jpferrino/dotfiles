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

link "$DOTFILES_DIR/tmux/tmux.conf" "$HOME/.tmux.conf"
link "$DOTFILES_DIR/nvim" "$HOME/.config/nvim"
link "$DOTFILES_DIR/wezterm" "$HOME/.config/wezterm"
link "$DOTFILES_DIR/bin/tmux-project" "$HOME/.local/bin/tmux-project"
link "$DOTFILES_DIR/bin/tmux-project-sync-claude-name" "$HOME/.local/bin/tmux-project-sync-claude-name"

# --- TPM (tmux plugin manager) bootstrap ---
# tmux.conf ends with `run '~/.tmux/plugins/tpm/tpm'`, which silently no-ops if
# TPM isn't cloned: no catppuccin, no tmux-fzf, no resurrect/continuum.
if [ ! -d "$HOME/.tmux/plugins/tpm" ]; then
  git clone https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"
fi
"$HOME/.tmux/plugins/tpm/bin/install_plugins"

echo "Listo. Si todavía no corriste packages/install-packages.sh, hacelo ahora."
