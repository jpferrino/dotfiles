#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DOTFILES_DIR/packages/lib/os.sh"
require_supported_platform

missing=""
for tool in git curl; do
  command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"
done
if [ -n "$missing" ]; then
  echo "Faltan herramientas base:$missing" >&2
  echo "Correr: ./packages/install-packages.sh" >&2
  exit 1
fi

for tool in go cargo bun python3; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "AVISO: falta '$tool'. Los plugins que lo necesitan van a quedar sin compilar." >&2
    echo "       Corré ./packages/install-packages.sh y ./packages/ensure-path.sh primero." >&2
  fi
done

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

# Symlinks colgados de la era tmux: sus targets ya no existen en el repo.
rm -f "$HOME/.local/bin/tmux-project"
rm -f "$HOME/.local/bin/tmux-project-sync-claude-name"

link "$DOTFILES_DIR/nvim" "$HOME/.config/nvim"
link "$DOTFILES_DIR/wezterm" "$HOME/.config/wezterm"

echo
echo "Listo. Pendientes que este script NO hace:"
echo "  - ./packages/install-packages.sh (si todavía no lo corriste)"
echo "  - gh auth login"
echo "  - :Lazy restore   dentro de neovim, para fijar las versiones de lazy-lock.json"
