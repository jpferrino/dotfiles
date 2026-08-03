#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/os.sh"
require_supported_platform

OS="$(os_name)"

# Los toolchains (go, rust, bun) no son para el uso diario: los necesitan los
# `[[build]]` de los plugins de herdr, que corren durante install.sh. Si faltan,
# `herdr plugin install` compila a medias y el plugin queda instalado pero roto.
#   go   -> usagebar (herdr-agent-usage)
#   rust -> herdr-navigator, herdr-file-viewer
#   bun  -> gh-pr
#   python3 -> termscope, claude-session-title (television lo instala termscope)
#   gh   -> gh-pr (autenticación con GitHub)

install_linux() {
  sudo apt-get update
  sudo apt-get install -y \
    ripgrep fd-find fzf wl-clipboard bats \
    curl git unzip python3 golang-go

  mkdir -p "$HOME/.local/bin"
  if ! command -v fd >/dev/null 2>&1; then
    ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"
  fi

  if ! command -v gh >/dev/null 2>&1; then
    sudo apt-get install -y gh \
      || echo "gh no está en los repos de esta distro; instalalo desde https://cli.github.com" >&2
  fi

  if ! command -v cargo >/dev/null 2>&1; then
    curl -fsSL https://sh.rustup.rs | sh -s -- -y --no-modify-path
  fi

  if ! command -v bun >/dev/null 2>&1; then
    curl -fsSL https://bun.sh/install | bash
  fi

  if ! command -v wezterm >/dev/null 2>&1 && command -v flatpak >/dev/null 2>&1; then
    flatpak install -y flathub org.wezfurlong.wezterm
  fi
}

install_macos() {
  if ! command -v brew >/dev/null 2>&1; then
    echo "Homebrew no está instalado. Instalalo primero:" >&2
    echo '  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"' >&2
    exit 1
  fi

  # fd viene con el nombre correcto en brew: no hace falta el symlink fdfind.
  # wl-clipboard es sólo Wayland; en macOS el portapapeles es pbcopy/pbpaste,
  # que ya trae el sistema.
  brew install ripgrep fd fzf bats-core git python3 go rust oven-sh/bun/bun gh
  brew install --cask wezterm

  mkdir -p "$HOME/.local/bin"
}

case "$OS" in
  linux) install_linux ;;
  macos) install_macos ;;
esac

# `|| true` para que un faltante no corte el resumen: conviene ver la lista
# completa de qué quedó afuera antes de seguir con los otros scripts.
echo
echo "Instalado:"
for tool in rg fd fzf bats git python3 go cargo bun gh; do
  tool_path="$(command -v "$tool" 2>/dev/null || true)"
  echo "  $tool = ${tool_path:-FALTA}"
done

if [ "$OS" = "linux" ]; then
  echo "  wl-copy = $(command -v wl-copy 2>/dev/null || echo FALTA)"
else
  echo "  pbcopy = $(command -v pbcopy 2>/dev/null || echo FALTA)"
fi

echo
echo "Si recién se instalaron rust o bun, corré packages/ensure-path.sh y abrí una shell nueva antes de seguir."
