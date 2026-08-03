#!/usr/bin/env bash
# Detección de plataforma compartida por los scripts de packages/.
#
# Todo acá tiene que correr en bash 3.2: macOS todavía trae esa versión en
# /bin/bash y los shebangs `/usr/bin/env bash` la levantan. Nada de `mapfile`,
# arrays asociativos ni `${var,,}`.

# os_name -> linux | macos
os_name() {
  case "$(uname -s)" in
    Linux) printf 'linux' ;;
    Darwin) printf 'macos' ;;
    *) printf 'unsupported' ;;
  esac
}

# os_arch -> x86_64 | arm64
os_arch() {
  case "$(uname -m)" in
    x86_64 | amd64) printf 'x86_64' ;;
    arm64 | aarch64) printf 'arm64' ;;
    *) printf 'unsupported' ;;
  esac
}

require_supported_platform() {
  local os arch
  os="$(os_name)"
  arch="$(os_arch)"
  if [ "$os" = "unsupported" ] || [ "$arch" = "unsupported" ]; then
    echo "Plataforma no soportada: $(uname -s) $(uname -m). Sólo linux/macos en x86_64/arm64." >&2
    exit 1
  fi
}

# Baja el JSON del último release y extrae la URL del asset pedido.
# Uso: github_latest_asset_url <owner/repo> <nombre-exacto-del-asset>
github_latest_asset_url() {
  local repo="$1" asset="$2" json url
  json="$(curl -fsSL "https://api.github.com/repos/$repo/releases/latest")"
  url="$(printf '%s' "$json" \
    | grep -o "\"browser_download_url\": *\"[^\"]*/$asset\"" \
    | sed -E 's/.*"(https[^"]+)"/\1/')"

  if [ -z "$url" ]; then
    echo "No encontré el asset $asset en el último release de $repo." >&2
    echo "Revisá manualmente: https://github.com/$repo/releases/latest" >&2
    return 1
  fi
  printf '%s' "$url"
}

# macOS pone en cuarentena todo lo bajado con curl; sin limpiar el xattr,
# Gatekeeper mata el binario con "cannot be opened because the developer
# cannot be verified" la primera vez que se ejecuta.
clear_quarantine() {
  [ "$(os_name)" = "macos" ] || return 0
  command -v xattr >/dev/null 2>&1 || return 0
  xattr -dr com.apple.quarantine "$1" 2>/dev/null || true
}
