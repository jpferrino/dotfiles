#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DOTFILES_DIR/packages/lib/os.sh"
require_supported_platform

# Preflight: cortar acá con un mensaje accionable es mucho mejor que dejar que
# `herdr plugin install` falle a mitad de camino y deje plugins compilados a
# medias. Cada plugin con [[build]] necesita su toolchain ANTES de instalarse.
missing=""
for tool in herdr git curl; do
  command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"
done
if [ -n "$missing" ]; then
  echo "Faltan herramientas base:$missing" >&2
  echo "herdr: curl -fsSL https://herdr.dev/install.sh | sh" >&2
  echo "el resto: ./packages/install-packages.sh" >&2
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
link "$DOTFILES_DIR/herdr/config.toml" "$HOME/.config/herdr/config.toml"
link "$DOTFILES_DIR/bin/herdr-worktree-launch" "$HOME/.local/bin/herdr-worktree-launch"
link "$DOTFILES_DIR/bin/herdr-open-ref" "$HOME/.local/bin/herdr-open-ref"

# --- herdr plugins ---
# El orden importa sólo para herdr-plus, que tiene que estar antes de que se
# linkeen sus TOML de layout. El resto es independiente.
#
# Cada plugin se fija a un commit revisado (--ref), no a HEAD: `herdr plugin
# install` corre código arbitrario del repo sin sandbox ni firma, así que
# instalar la rama default en cada máquina nueva significa confiar a ciegas en
# cualquier cambio que el autor haya pusheado después de que revisamos esto.
# Para actualizar un plugin: revisar el diff del repo, correr
# `herdr plugin install <repo> --ref <sha-nuevo> --yes` a mano, y actualizar
# el sha acá.
install_herdr_plugin() {
  local repo="$1" ref="$2"
  echo "--- plugin: $repo @ $ref"
  herdr plugin install "$repo" --ref "$ref" --yes
}

install_herdr_plugin "cloudmanic/herdr-plus" "a9aca9da3ca6d7406f3d878a1df1c1b9775e2723"

# Los TOML de layout van al config dir que herdr le asigna al plugin
# (HERDR_PLUGIN_CONFIG_DIR); ~/.config/herdr-plus es sólo el fallback legacy
# para correr el binario standalone, y herdr lo ignora.
HERDR_PLUS_CONFIG_DIR="$(herdr plugin config-dir cloudmanic.herdr-plus)"
link "$DOTFILES_DIR/herdr-plus/projects" "$HERDR_PLUS_CONFIG_DIR/projects"
link "$DOTFILES_DIR/herdr-plus/worktrees" "$HERDR_PLUS_CONFIG_DIR/worktrees"

install_herdr_plugin "persiyanov/herdr-reviewr"          "1068100ec5553f51f7527f60fb08055d7f2fd29e"  # prefix+r    diff + CI
install_herdr_plugin "lmilojevicc/herdr-splits.nvim"     "107273e004e4f7ef07f13c83164d2cb2c51df65d"  # ctrl+hjkl   panes <-> nvim
install_herdr_plugin "qu8n/herdr-automatic-rename"       "a7ff28aa0ddb628a3662764b5268b0ebd1473b56"  # tabs con nombre de proceso
install_herdr_plugin "third774/herdr-last-workspace"     "8b55ebf15deaa52b49ff1c2500aab0c19c729420"  # prefix+space
install_herdr_plugin "smarzban/herdr-file-viewer"        "350f3f5be79d136933ba36c8c8dd60f79df28002"  # prefix+ctrl+e, prefix+;  (rust)
install_herdr_plugin "iurysza/termscope"                 "cbc6da8103c263343b7082e27e804cc91312f944"  # prefix+f    (python3 + television)
install_herdr_plugin "JanTvrdik/herdr-command-palette"   "eab940018c2135ac23718efa11e23e9dddcd2a75"  # prefix+p    (fzf)
install_herdr_plugin "thanhdat77/herdr-navigator"        "ccacb217bccd509bd99c49c80fadd09f5cc3e354"  # prefix+t    (rust)
install_herdr_plugin "wyattjoh/herdr-plugin-gh-pr"       "6fe22de9a90c569f2186595cfddc3707f55ba1bd"  # prefix+c, token $pr  (bun + gh)
install_herdr_plugin "senna-lang/herdr-agent-usage"      "c54eba59d35e01daad6a71d07f55a7fba221e72a"  # prefix+d, filas $limit/$context  (go)

install_herdr_plugin "bcihanc/herdr-claude-session-title" "b718bb1daa7c575978faf29339bc7596ae103483"
herdr plugin action invoke bcihanc.claude-session-title.install

echo
echo "Listo. Pendientes que este script NO hace:"
echo "  - ./packages/install-packages.sh (si todavía no lo corriste)"
echo "  - herdr integration install claude|codex|pi"
echo "  - gh auth login   (lo necesita el plugin gh-pr)"
echo "  - :Lazy restore   dentro de neovim, para fijar las versiones de lazy-lock.json"
