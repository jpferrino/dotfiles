#!/usr/bin/env bash
set -euo pipefail

# install.sh deja symlinks en ~/.local/bin y los toolchains se instalan en
# ~/.cargo/bin y ~/.bun/bin. Ninguno de los tres está en el PATH por defecto —
# ni en zsh (macOS) ni en la mayoría de las distros — así que sin este paso
# `herdr-open-ref`, `nvim` y las builds de plugins "no existen".

MARKER="# dotfiles: PATH"
BLOCK='# dotfiles: PATH
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$HOME/.bun/bin:$PATH"'

ensure_block() {
  local rc="$1"
  [ -e "$rc" ] || touch "$rc"

  if grep -qF "$MARKER" "$rc"; then
    echo "Ya estaba configurado: $rc"
    return 0
  fi

  printf '\n%s\n' "$BLOCK" >> "$rc"
  echo "PATH agregado a $rc"
}

# Se escriben los rc de las dos shells a propósito: macOS arranca en zsh y la
# mayoría de las distros en bash, pero es normal tener las dos instaladas y
# saltar de una a la otra. El bloque es idempotente, así que no molesta.
ensure_block "$HOME/.zshrc"
ensure_block "$HOME/.bashrc"

echo
echo "Abrí una shell nueva (o 'source ~/.zshrc') para que tome efecto."
