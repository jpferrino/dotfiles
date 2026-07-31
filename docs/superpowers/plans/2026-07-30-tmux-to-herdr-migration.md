# Migración de tmux a herdr Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reemplazar tmux por herdr como multiplexor de terminal en el repo
de dotfiles, portando el launcher por proyecto, el bridge nvim↔agente, la
navegación por teclado y sumando el panel de diff/CI y el rename-sync
nativos del ecosistema herdr.

**Architecture:** herdr + un puñado de sus plugins públicos (`herdr-plus`,
`herdr-reviewr`, `herdr-splits.nvim`, `herdr-claude-session-title`) cubren
la mayor parte del trabajo; lo que no cubren (elegir rama/worktree por
teclado, abrir un archivo referenciado por el agente) se resuelve con dos
scripts bash chicos y funciones puras testeadas, siguiendo el mismo patrón
que ya usaba `bin/lib/tmux-project-lib.sh`.

**Tech Stack:** bash, herdr (config TOML), Lua/lazy.nvim, bats-core,
python3 (validación de TOML en tests, y requerido por
`herdr-claude-session-title`).

## Global Constraints

- Spec: `docs/superpowers/specs/2026-07-30-herdr-migration-design.md`
  (leída y corregida — usar esa versión, no la primera).
- herdr >= 0.7.0, ya instalado en esta máquina (`~/.local/bin/herdr`,
  v0.7.5). `python3` en PATH (confirmado: 3.12.3, con `tomllib`).
- Prefix de herdr: `ctrl+b` (default — igual que tmux, se deja explícito en
  `config.toml` de todas formas).
- Repos con `herdr-plus` Projects/Worktree-Auto-Layout: `aical`
  (`~/Projects/aical`) y `dotfiles` (`~/Projects/dotfiles`) — los únicos
  dos repos en uso activo.
- Convención de paso de argumentos multi-valor entre funciones bash puras:
  join con `\x1f` (reusar el patrón exacto de
  `bin/lib/tmux-project-lib.sh:resolve_launch_plan`), split del lado del
  caller con `IFS=$'\x1f' read -r -a arr <<< "$valor"`.
- Política de stubbing en tests: stubear solo binarios de terceros pesados
  o interactivos (`herdr`, `claude`, `nvim`, `fzf`, `wl-paste`) con shims
  de shell en el `PATH` del test; nunca mockear lógica propia; funciones
  puras llevan tests unitarios reales; `git` corre siempre real contra
  repos temporales (nunca stubeado).
- Patrón de `install.sh`: la función `link() { ... }` ya existente
  (backup de lo que no sea symlink, luego `ln -sfn`) se reutiliza tal cual
  para todo symlink nuevo — no se toca su implementación.
- Sin comentarios salvo que expliquen un WHY no obvio. Sin emojis.

---

## Task 1: Eliminar todo lo de tmux

**Files:**
- Delete: `tmux/tmux.conf`
- Delete: `bin/tmux-project`
- Delete: `bin/tmux-project-sync-claude-name`
- Delete: `bin/lib/tmux-project-lib.sh`
- Delete: `tests/tmux-project-lib.bats`
- Delete: `tests/tmux-project-plain.bats`
- Delete: `tests/tmux-project-git.bats`
- Delete: `tests/tmux-project-sync-claude-name.bats`
- Modify: `install.sh`

**Interfaces:**
- Produces: `install.sh` sin ninguna referencia a tmux — las tareas
  siguientes agregan sus propios `link` calls a este archivo.

- [ ] **Step 1: Borrar los archivos de tmux**

```bash
cd ~/Projects/dotfiles
rm -rf tmux
rm -f bin/tmux-project bin/tmux-project-sync-claude-name bin/lib/tmux-project-lib.sh
rm -f tests/tmux-project-lib.bats tests/tmux-project-plain.bats \
      tests/tmux-project-git.bats tests/tmux-project-sync-claude-name.bats
```

- [ ] **Step 2: Sacar las referencias a tmux de `install.sh`**

Contenido completo esperado de `install.sh` después del cambio:

```bash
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

echo "Listo. Si todavía no corriste packages/install-packages.sh, hacelo ahora."
```

- [ ] **Step 3: Confirmar que no queda ninguna referencia a tmux, salvo la
  conocida en `claude-bridge.lua`**

**No tocar `nvim/lua/user/claude-bridge.lua` en esta task.** Ese archivo
sigue llamando a `tmux send-keys`/`tmux list-panes` — es esperado y
correcto: sigue siendo el bridge nvim→Claude en funciones hasta que la
Task 9 lo reemplace por completo por `herdr-bridge.lua`. Dejarlo roto o a
medias acá sería peor que dejarlo tal cual está (que sigue andando con
tmux mientras tmux siga instalado, o fallando con un warning si no —
comportamiento ya existente, no nuevo). Tampoco tocar
`wezterm/wezterm.lua` — su keybinding `Super+p` queda apuntando al
`tmux-project` ya borrado por esta misma task (se corrige recién en la
Task 6, que es quien crea su reemplazo).

Run: `grep -ril tmux ~/Projects/dotfiles --include='*.sh' --include='*.lua' --include='*.toml'`
Expected: solo dos coincidencias — `nvim/lua/user/claude-bridge.lua` (la
excepción documentada arriba) y `wezterm/wezterm.lua` (idem). Si aparece
cualquier otro archivo, investigar antes de commitear.

- [ ] **Step 4: Commit**

```bash
cd ~/Projects/dotfiles
git add -A
git commit -m "Remove tmux config, launcher and tests (herdr replaces it)"
```

---

## Task 2: `herdr/config.toml` base (tema, notificaciones, sidebar)

**Files:**
- Create: `herdr/config.toml`
- Modify: `install.sh`
- Test: `tests/herdr-config.bats`

**Interfaces:**
- Produces: `herdr/config.toml` con las secciones `[theme]`, `[ui.toast]`,
  `[ui.sidebar.spaces]`, `[ui.sidebar.agents]` — las tareas 3, 7 y 8 le
  agregan bloques `[[keys.command]]` al final, sin tocar estas secciones.

- [ ] **Step 1: Crear `herdr/config.toml`**

```toml
[keys]
prefix = "ctrl+b"

[theme]
name = "catppuccin"

[ui.toast]
delivery = "system"

[ui.sidebar.spaces]
rows = [
  ["state_icon", "workspace"],
  ["branch", "git_status"],
]

[ui.sidebar.agents]
rows = [
  ["state_icon", "workspace", "tab"],
  ["agent"],
]
```

- [ ] **Step 2: Symlink en `install.sh`**

Agregar esta línea después de `link "$DOTFILES_DIR/wezterm" "$HOME/.config/wezterm"`:

```bash
link "$DOTFILES_DIR/herdr/config.toml" "$HOME/.config/herdr/config.toml"
```

- [ ] **Step 3: Escribir el test de sintaxis TOML**

```bash
#!/usr/bin/env bats

@test "herdr/config.toml es TOML válido" {
  run python3 -c "import tomllib; tomllib.load(open('$BATS_TEST_DIRNAME/../herdr/config.toml', 'rb'))"
  [ "$status" -eq 0 ]
}

@test "herdr/config.toml define theme catppuccin" {
  run python3 -c "
import tomllib
cfg = tomllib.load(open('$BATS_TEST_DIRNAME/../herdr/config.toml', 'rb'))
assert cfg['theme']['name'] == 'catppuccin'
"
  [ "$status" -eq 0 ]
}
```

- [ ] **Step 4: Correr el test**

Run: `bats tests/herdr-config.bats`
Expected: `2 tests, 0 failures`

- [ ] **Step 5: Commit**

```bash
git add herdr/config.toml install.sh tests/herdr-config.bats
git commit -m "Add base herdr config.toml (theme, notifications, sidebar)"
```

---

## Task 3: Instalar los plugins de herdr en `install.sh`

**Files:**
- Modify: `install.sh`
- Modify: `herdr/config.toml`

**Interfaces:**
- Consumes: `herdr/config.toml` de la Task 2 (agrega un bloque
  `[[keys.command]]` al final, después de `[ui.sidebar.agents]`).
- Produces: `install.sh` instala `herdr-plus`, `herdr-reviewr`,
  `herdr-splits.nvim` (lado herdr) y `herdr-claude-session-title` cada vez
  que se corre.

- [ ] **Step 1: Agregar el bootstrap de plugins a `install.sh`**

**Corrección (encontrada al implementar):** `herdr plugin install` pide
confirmación interactiva (`[y/N]`) salvo que se le pase `-y`/`--yes`
(confirmado contra `herdr plugin install --help` en esta máquina). Sin ese
flag, correr `install.sh` sin una TTY real (por ejemplo desde este mismo
flujo de subagentes) aborta con exit 2 apenas llega al primer plugin,
`set -e` mediante. El bloque de abajo ya incluye `--yes`.

Insertar este bloque justo antes de la línea final
`echo "Listo. Si todavía no corriste packages/install-packages.sh, hacelo ahora."`:

```bash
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
```

- [ ] **Step 2: Agregar el keybinding para abrir el panel de reviewr**

Agregar al final de `herdr/config.toml`:

```toml

[[keys.command]]
key = "prefix+r"
type = "plugin_action"
command = "persiyanov.reviewr.toggle"
description = "panel de diff + CI"
```

- [ ] **Step 3: Verificar la sintaxis del `config.toml` actualizado**

Run: `bats tests/herdr-config.bats`
Expected: `2 tests, 0 failures` (sigue pasando con el bloque nuevo agregado).

- [ ] **Step 4: Correr `install.sh` dos veces desde una TTY real y
  confirmar que la segunda corrida no falla por reinstalar un plugin ya
  instalado**

Run (desde una terminal real, no un subprocess sin TTY):
`./install.sh && ./install.sh`
Expected: ambas corridas terminan con el mensaje final "Listo...", sin
abortar por `set -e`, y `herdr plugin list` muestra los 4 plugins
instalados y `enabled`. Con `--yes` ya puesto (Step 1), reinstalar un
plugin existente no es un error para esta versión de herdr — no debería
hacer falta ningún fallback adicional. Si de todas formas la segunda
corrida aborta, agregar `|| true` al final de la línea
`herdr plugin install "$repo" --yes` dentro de `install_herdr_plugin` y
volver a correr este Step para confirmar que con ese cambio sí es
idempotente.

- [ ] **Step 5: Commit**

```bash
git add install.sh herdr/config.toml
git commit -m "Install herdr-plus, herdr-reviewr, herdr-splits and herdr-claude-session-title"
```

---

## Task 4: Layouts declarativos de `herdr-plus` (Projects + Worktree Auto-Layout)

**Files:**
- Create: `herdr-plus/projects/aical.toml`
- Create: `herdr-plus/projects/dotfiles.toml`
- Create: `herdr-plus/worktrees/aical.toml`
- Create: `herdr-plus/worktrees/dotfiles.toml`
- Modify: `install.sh`
- Test: `tests/herdr-plus-layouts.bats`

**Interfaces:**
- Consumes: nada de tareas anteriores.
- Produces: nada que otras tareas consuman — son archivos de datos
  terminales.

- [ ] **Step 1: Crear los Projects**

`herdr-plus/projects/aical.toml`:

```toml
name = "aical"
description = "App principal (TypeScript + React Native/Expo + Supabase)"
working_dir = "~/Projects/aical"

[[tabs]]
name = "claude"
command = "claude"
```

`herdr-plus/projects/dotfiles.toml`:

```toml
name = "dotfiles"
description = "Configuración de shell, herdr, neovim y WezTerm"
working_dir = "~/Projects/dotfiles"

[[tabs]]
name = "claude"
command = "claude"
```

- [ ] **Step 2: Crear los Worktree Auto-Layout**

`herdr-plus/worktrees/aical.toml`:

```toml
repo = "aical"

[[tabs]]
name = "claude"
command = "claude"
```

`herdr-plus/worktrees/dotfiles.toml`:

```toml
repo = "dotfiles"

[[tabs]]
name = "claude"
command = "claude"
```

- [ ] **Step 3: Symlinks en `install.sh`**

Agregar después de la línea del symlink de `herdr/config.toml`:

```bash
link "$DOTFILES_DIR/herdr-plus/projects" "$HOME/.config/herdr-plus/projects"
link "$DOTFILES_DIR/herdr-plus/worktrees" "$HOME/.config/herdr-plus/worktrees"
```

- [ ] **Step 4: Escribir el test**

```bash
#!/usr/bin/env bats

check_toml_key() {
  local file="$1" key="$2" expected="$3"
  python3 -c "
import tomllib
cfg = tomllib.load(open('$file', 'rb'))
assert cfg['$key'] == '$expected', cfg['$key']
"
}

@test "herdr-plus/projects/aical.toml es TOML válido con name correcto" {
  run check_toml_key "$BATS_TEST_DIRNAME/../herdr-plus/projects/aical.toml" name aical
  [ "$status" -eq 0 ]
}

@test "herdr-plus/projects/dotfiles.toml es TOML válido con name correcto" {
  run check_toml_key "$BATS_TEST_DIRNAME/../herdr-plus/projects/dotfiles.toml" name dotfiles
  [ "$status" -eq 0 ]
}

@test "herdr-plus/worktrees/aical.toml matchea el repo aical" {
  run check_toml_key "$BATS_TEST_DIRNAME/../herdr-plus/worktrees/aical.toml" repo aical
  [ "$status" -eq 0 ]
}

@test "herdr-plus/worktrees/dotfiles.toml matchea el repo dotfiles" {
  run check_toml_key "$BATS_TEST_DIRNAME/../herdr-plus/worktrees/dotfiles.toml" repo dotfiles
  [ "$status" -eq 0 ]
}
```

- [ ] **Step 5: Correr el test**

Run: `bats tests/herdr-plus-layouts.bats`
Expected: `4 tests, 0 failures`

- [ ] **Step 6: Commit**

```bash
git add herdr-plus install.sh tests/herdr-plus-layouts.bats
git commit -m "Add herdr-plus Projects and Worktree Auto-Layout files for aical and dotfiles"
```

---

## Task 5: `bin/lib/herdr-project-lib.sh` — funciones puras

**Files:**
- Create: `bin/lib/herdr-project-lib.sh`
- Test: `tests/herdr-project-lib.bats`

**Interfaces:**
- Produces:
  - `slugify <raw>` → stdout, slug en minúsculas separado por guiones.
  - `sanitize_label <raw>` → stdout, espacios colapsados a `-`, sin `.`/`:`.
  - `default_session_name <dir> [<branch>]` → stdout, nombre por defecto.
  - `is_git_repo <dir>` → exit code (0 = es repo git).
  - `resolve_worktree_launch <worktree_mode Sí|No> <branch_choice> <session_label>`
    → 3 líneas por stdout: `MODE` (`worktree`|`checkout`|`none`),
    `CHECKOUT_BRANCH` (vacío salvo `MODE=checkout`), `HERDR_ARGS`
    (join con `\x1f` de los args a pasarle a `herdr worktree create` o
    `herdr workspace create` según `MODE`).
  - Consumida por Task 6 (`bin/herdr-worktree-launch`).

- [ ] **Step 1: Escribir la librería**

```bash
#!/usr/bin/env bash
# Pure/testable helper functions for herdr-worktree-launch.
# is_git_repo shells out to git only — no network, no herdr, no prompts.

slugify() {
  local raw="$1"
  printf '%s' "$raw" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'
}

sanitize_label() {
  local raw="$1"
  printf '%s' "$raw" | tr -s '[:space:]' '-' | tr -d '.:'
}

default_session_name() {
  local dir="$1" branch="${2:-}"
  local base
  base="$(basename "$dir")"
  if [ -n "$branch" ]; then
    sanitize_label "${base}-${branch}"
  else
    sanitize_label "$base"
  fi
}

is_git_repo() {
  git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1
}

# resolve_worktree_launch <worktree_mode Sí|No> <branch_choice> <session_label>
# Prints 3 lines: MODE (worktree|checkout|none), CHECKOUT_BRANCH (may be
# empty), HERDR_ARGS (joined with \x1f — args to append after
# `herdr worktree create` when MODE=worktree, or after
# `herdr workspace create` when MODE is checkout or none).
resolve_worktree_launch() {
  local worktree_mode="$1" branch_choice="$2" session_label="$3"

  local mode="none"
  local checkout_branch=""
  local herdr_args=(--label "$session_label")

  if [ "$worktree_mode" = "Sí" ]; then
    mode="worktree"
    herdr_args=(--branch "$branch_choice" --label "$session_label")
  elif [ -n "$branch_choice" ]; then
    mode="checkout"
    checkout_branch="$branch_choice"
  fi

  printf '%s\n' "$mode"
  printf '%s\n' "$checkout_branch"
  printf '%s\x1f' "${herdr_args[@]}"
  printf '\n'
}
```

- [ ] **Step 2: Escribir los tests**

```bash
#!/usr/bin/env bats

setup() {
  source "$BATS_TEST_DIRNAME/../bin/lib/herdr-project-lib.sh"
}

@test "slugify lowercases and dashes non-alnum" {
  result="$(slugify "Feature/Auth Refactor!")"
  [ "$result" = "feature-auth-refactor" ]
}

@test "slugify trims leading and trailing dashes" {
  result="$(slugify "--Weird--")"
  [ "$result" = "weird" ]
}

@test "sanitize_label strips dots and colons" {
  result="$(sanitize_label "my.repo:name")"
  [ "$result" = "myreponame" ]
}

@test "sanitize_label collapses whitespace to dashes" {
  result="$(sanitize_label "my repo   name")"
  [ "$result" = "my-repo-name" ]
}

@test "default_session_name uses dir basename when no branch given" {
  result="$(default_session_name "/home/juanpablo/Projects/aical")"
  [ "$result" = "aical" ]
}

@test "default_session_name appends sanitized branch suffix" {
  result="$(default_session_name "/home/juanpablo/Projects/aical" "feature.x")"
  [ "$result" = "aical-featurex" ]
}

@test "is_git_repo returns success for a real git repo" {
  tmp="$(mktemp -d)"
  git init -q "$tmp"
  run is_git_repo "$tmp"
  [ "$status" -eq 0 ]
  rm -rf "$tmp"
}

@test "is_git_repo returns failure for a plain directory" {
  tmp="$(mktemp -d)"
  run is_git_repo "$tmp"
  [ "$status" -ne 0 ]
  rm -rf "$tmp"
}

@test "resolve_worktree_launch: worktree Sí arma --branch y --label" {
  run resolve_worktree_launch "Sí" "feature-x" "mi-sesion"
  [ "$status" -eq 0 ]
  mapfile -t lines <<< "$output"
  [ "${lines[0]}" = "worktree" ]
  [ "${lines[1]}" = "" ]
  [[ "${lines[2]}" == *"--branch"*"feature-x"*"--label"*"mi-sesion"* ]]
}

@test "resolve_worktree_launch: sin worktree con rama elegida hace checkout" {
  run resolve_worktree_launch "No" "feature-x" "mi-sesion"
  [ "$status" -eq 0 ]
  mapfile -t lines <<< "$output"
  [ "${lines[0]}" = "checkout" ]
  [ "${lines[1]}" = "feature-x" ]
  [[ "${lines[2]}" == *"--label"*"mi-sesion"* ]]
  [[ "${lines[2]}" != *"--branch"* ]]
}

@test "resolve_worktree_launch: sin worktree y sin rama elegida no hace nada especial" {
  run resolve_worktree_launch "No" "" "mi-sesion"
  [ "$status" -eq 0 ]
  mapfile -t lines <<< "$output"
  [ "${lines[0]}" = "none" ]
  [ "${lines[1]}" = "" ]
  [[ "${lines[2]}" == *"--label"*"mi-sesion"* ]]
}
```

- [ ] **Step 3: Correr los tests**

Run: `bats tests/herdr-project-lib.bats`
Expected: `11 tests, 0 failures` (era un error de conteo en la versión
original de este plan — el bloque de tests del Step 2 siempre tuvo 11:
2+2+2+2+3)

- [ ] **Step 4: Commit**

```bash
git add bin/lib/herdr-project-lib.sh tests/herdr-project-lib.bats
git commit -m "Add pure helper functions for the herdr worktree launcher"
```

---

## Task 6: `bin/herdr-worktree-launch` — picker de rama/worktree

**Files:**
- Create: `bin/herdr-worktree-launch`
- Modify: `install.sh`
- Modify: `wezterm/wezterm.lua`
- Test: `tests/herdr-worktree-launch.bats`

**Interfaces:**
- Consumes: `bin/lib/herdr-project-lib.sh` (Task 5) —
  `is_git_repo`, `default_session_name`, `sanitize_label`, `slugify`,
  `resolve_worktree_launch`.

- [ ] **Step 1: Escribir el script**

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/herdr-project-lib.sh"

REPO="${1:-$PWD}"
REPO="$(cd "$REPO" && pwd)"

if ! is_git_repo "$REPO"; then
  echo "No es un repo git: $REPO" >&2
  exit 1
fi

DEFAULT_LABEL="$(default_session_name "$REPO")"
read -r -p "Nombre de sesión [$DEFAULT_LABEL]: " SESSION_LABEL
SESSION_LABEL="${SESSION_LABEL:-$DEFAULT_LABEL}"
SESSION_LABEL="$(sanitize_label "$SESSION_LABEL")"

WORKTREE_MODE="$(printf '%s\n' "Sí" "No" | fzf --prompt="¿Worktree?> " --height=40% --reverse)"
[ -n "$WORKTREE_MODE" ] || { echo "No se eligió si usar worktree." >&2; exit 1; }

BRANCH_CHOICE=""
if [ "$WORKTREE_MODE" = "Sí" ]; then
  BRANCH_CHOICE="$( { printf '%s\n' "+ Nueva rama"; git -C "$REPO" branch --format='%(refname:short)'; } \
    | fzf --prompt="Rama para el worktree> " --height=40% --reverse )"
  [ -n "$BRANCH_CHOICE" ] || { echo "No se eligió rama." >&2; exit 1; }
  if [ "$BRANCH_CHOICE" = "+ Nueva rama" ]; then
    read -r -p "Nombre para la rama nueva [$SESSION_LABEL]: " NEW_BRANCH
    BRANCH_CHOICE="$(slugify "${NEW_BRANCH:-$SESSION_LABEL}")"
  fi
else
  BRANCH_CHOICE="$( { printf '%s\n' "(quedarme en la rama actual)"; git -C "$REPO" branch --format='%(refname:short)'; } \
    | fzf --prompt="Rama> " --height=40% --reverse )"
  [ -n "$BRANCH_CHOICE" ] || { echo "No se eligió rama." >&2; exit 1; }
  if [ "$BRANCH_CHOICE" = "(quedarme en la rama actual)" ]; then
    BRANCH_CHOICE=""
  fi
fi

mapfile -t PLAN < <(resolve_worktree_launch "$WORKTREE_MODE" "$BRANCH_CHOICE" "$SESSION_LABEL")
MODE="${PLAN[0]}"
CHECKOUT_BRANCH="${PLAN[1]}"
IFS=$'\x1f' read -r -a HERDR_ARGS <<< "${PLAN[2]}"

case "$MODE" in
  worktree)
    herdr worktree create --cwd "$REPO" "${HERDR_ARGS[@]}"
    ;;
  checkout)
    git -C "$REPO" checkout "$CHECKOUT_BRANCH"
    herdr workspace create --cwd "$REPO" "${HERDR_ARGS[@]}"
    ;;
  none)
    herdr workspace create --cwd "$REPO" "${HERDR_ARGS[@]}"
    ;;
esac
```

- [ ] **Step 2: Hacerlo ejecutable**

Run: `chmod +x bin/herdr-worktree-launch`

- [ ] **Step 3: Symlink en `install.sh`**

Agregar después de la línea del symlink de `herdr-plus/worktrees`:

```bash
link "$DOTFILES_DIR/bin/herdr-worktree-launch" "$HOME/.local/bin/herdr-worktree-launch"
```

- [ ] **Step 4: Escribir los tests de integración**

```bash
#!/usr/bin/env bats

setup() {
  FAKE_BIN="$(mktemp -d)"
  HERDR_LOG="$(mktemp)"
  FZF_QUEUE="$(mktemp)"

  cat > "$FAKE_BIN/herdr" <<EOF
#!/usr/bin/env bash
echo "\$@" >> "$HERDR_LOG"
EOF
  chmod +x "$FAKE_BIN/herdr"

  # Same fzf shim contract as the old tmux-project tests: drains stdin,
  # returns one queued answer per invocation.
  cat > "$FAKE_BIN/fzf" <<EOF
#!/usr/bin/env bash
cat >/dev/null
head -n1 "$FZF_QUEUE"
sed -i '1d' "$FZF_QUEUE"
EOF
  chmod +x "$FAKE_BIN/fzf"

  REPO_DIR="$(mktemp -d /tmp/hwlXXXXXX)"
  git -C "$REPO_DIR" init -q
  git -C "$REPO_DIR" config user.email test@example.com
  git -C "$REPO_DIR" config user.name test
  git -C "$REPO_DIR" commit -q --allow-empty -m "initial"
  git -C "$REPO_DIR" checkout -q -b feature-existing
  git -C "$REPO_DIR" commit -q --allow-empty -m "work on feature-existing"
  git -C "$REPO_DIR" checkout -q master 2>/dev/null || git -C "$REPO_DIR" checkout -q main
}

teardown() {
  rm -rf "$FAKE_BIN" "$REPO_DIR" "$HERDR_LOG" "$FZF_QUEUE"
}

@test "worktree con rama existente llama herdr worktree create con --branch" {
  printf 'Sí\nfeature-existing\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" bash -c "echo '' | '$BATS_TEST_DIRNAME/../bin/herdr-worktree-launch' '$REPO_DIR'"

  run cat "$HERDR_LOG"
  [[ "$output" == *"worktree create"* ]]
  [[ "$output" == *"--cwd $REPO_DIR"* ]]
  [[ "$output" == *"--branch feature-existing"* ]]
}

@test "sin worktree con rama existente hace checkout real y llama workspace create" {
  printf 'No\nfeature-existing\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" bash -c "echo '' | '$BATS_TEST_DIRNAME/../bin/herdr-worktree-launch' '$REPO_DIR'"

  run git -C "$REPO_DIR" branch --show-current
  [ "$output" = "feature-existing" ]

  run cat "$HERDR_LOG"
  [[ "$output" == *"workspace create"* ]]
  [[ "$output" == *"--cwd $REPO_DIR"* ]]
}

@test "sin worktree quedándose en la rama actual no hace checkout" {
  ORIGINAL_BRANCH="$(git -C "$REPO_DIR" branch --show-current)"
  printf 'No\n(quedarme en la rama actual)\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" bash -c "echo '' | '$BATS_TEST_DIRNAME/../bin/herdr-worktree-launch' '$REPO_DIR'"

  run git -C "$REPO_DIR" branch --show-current
  [ "$output" = "$ORIGINAL_BRANCH" ]

  run cat "$HERDR_LOG"
  [[ "$output" == *"workspace create"* ]]
}

@test "worktree con rama nueva pide el nombre y llama herdr worktree create" {
  printf 'Sí\n+ Nueva rama\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" bash -c "printf '\nbrand-new-feature\n' | '$BATS_TEST_DIRNAME/../bin/herdr-worktree-launch' '$REPO_DIR'"

  run cat "$HERDR_LOG"
  [[ "$output" == *"worktree create"* ]]
  [[ "$output" == *"--branch brand-new-feature"* ]]
}
```

- [ ] **Step 5: Correr los tests**

Run: `bats tests/herdr-worktree-launch.bats`
Expected: `4 tests, 0 failures`

- [ ] **Step 6: Apuntar el keybind de WezTerm al script nuevo**

Task 1 dejó `wezterm/wezterm.lua` con `keys = {}` porque el
`Super+p → tmux-project` original apuntaba a un binario que ya no existe.
Reemplazar ese bloque para que apunte a este script:

```lua
  keys = {
    {
      key = "p",
      mods = "SUPER",
      action = wezterm.action.SpawnCommandInNewWindow({
        args = { os.getenv("HOME") .. "/.local/bin/herdr-worktree-launch" },
      }),
    },
  },
```

- [ ] **Step 7: Confirmar que no quedan referencias a tmux fuera de
  `claude-bridge.lua`**

Run: `grep -ril tmux ~/Projects/dotfiles --include='*.sh' --include='*.lua' --include='*.toml'`
Expected: la única coincidencia es `nvim/lua/user/claude-bridge.lua`
(pendiente hasta la Task 9) — `wezterm/wezterm.lua` ya no debe aparecer.

- [ ] **Step 8: Commit**

```bash
git add bin/herdr-worktree-launch install.sh wezterm/wezterm.lua tests/herdr-worktree-launch.bats
git commit -m "Add herdr-worktree-launch: keyboard branch/worktree picker"
```

---

## Task 7: `bin/herdr-open-ref` — abrir en nvim lo que copiaste en copy-mode

**Files:**
- Create: `bin/lib/herdr-open-ref-lib.sh`
- Create: `bin/herdr-open-ref`
- Modify: `herdr/config.toml`
- Modify: `install.sh`
- Test: `tests/herdr-open-ref-lib.bats`
- Test: `tests/herdr-open-ref.bats`

**Interfaces:**
- Produces: `parse_file_ref <text>` → 2 líneas por stdout: `FILE`, `LINE`
  (vacía si `text` no tenía sufijo `:N`).

- [ ] **Step 1: Escribir la función pura**

```bash
#!/usr/bin/env bash
# Pure helper for herdr-open-ref: splits "path[:line]" text into two
# lines, FILE and LINE (LINE empty when no line number is present).

parse_file_ref() {
  local raw="$1"
  raw="$(printf '%s' "$raw" | tr -d '\n')"
  raw="$(printf '%s' "$raw" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"

  if [[ "$raw" =~ ^(.+):([0-9]+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
    printf '%s\n' "${BASH_REMATCH[2]}"
  else
    printf '%s\n' "$raw"
    printf '\n'
  fi
}
```

- [ ] **Step 2: Tests de la función pura**

```bash
#!/usr/bin/env bats

setup() {
  source "$BATS_TEST_DIRNAME/../bin/lib/herdr-open-ref-lib.sh"
}

@test "parse_file_ref separa archivo y línea" {
  mapfile -t lines < <(parse_file_ref "src/foo.ts:42")
  [ "${lines[0]}" = "src/foo.ts" ]
  [ "${lines[1]}" = "42" ]
}

@test "parse_file_ref sin línea deja LINE vacío" {
  mapfile -t lines < <(parse_file_ref "src/foo.ts")
  [ "${lines[0]}" = "src/foo.ts" ]
  [ "${#lines[@]}" -eq 1 ]
}

@test "parse_file_ref recorta espacios y newline del portapapeles" {
  mapfile -t lines < <(parse_file_ref "  src/foo.ts:7
")
  [ "${lines[0]}" = "src/foo.ts" ]
  [ "${lines[1]}" = "7" ]
}
```

- [ ] **Step 3: Correr los tests de la función pura**

Run: `bats tests/herdr-open-ref-lib.bats`
Expected: `3 tests, 0 failures`

- [ ] **Step 4: Escribir el script**

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/herdr-open-ref-lib.sh"

mapfile -t REF < <(parse_file_ref "$(wl-paste)")
FILE="${REF[0]}"
LINE="${REF[1]:-}"

if [ -n "$LINE" ]; then
  exec nvim "+$LINE" "$FILE"
else
  exec nvim "$FILE"
fi
```

- [ ] **Step 5: Hacerlo ejecutable**

Run: `chmod +x bin/herdr-open-ref`

- [ ] **Step 6: Test de integración del script completo**

```bash
#!/usr/bin/env bats

setup() {
  FAKE_BIN="$(mktemp -d)"
  NVIM_LOG="$(mktemp)"
  CLIP_CONTENT="$(mktemp)"

  cat > "$FAKE_BIN/nvim" <<EOF
#!/usr/bin/env bash
echo "\$@" >> "$NVIM_LOG"
EOF
  chmod +x "$FAKE_BIN/nvim"

  cat > "$FAKE_BIN/wl-paste" <<EOF
#!/usr/bin/env bash
cat "$CLIP_CONTENT"
EOF
  chmod +x "$FAKE_BIN/wl-paste"
}

teardown() {
  rm -rf "$FAKE_BIN" "$NVIM_LOG" "$CLIP_CONTENT"
}

@test "abre nvim en la línea correcta cuando el portapapeles trae archivo:línea" {
  printf 'src/foo.ts:42' > "$CLIP_CONTENT"
  PATH="$FAKE_BIN:$PATH" "$BATS_TEST_DIRNAME/../bin/herdr-open-ref"

  run cat "$NVIM_LOG"
  [ "$output" = "+42 src/foo.ts" ]
}

@test "abre nvim sin +línea cuando el portapapeles solo trae el archivo" {
  printf 'src/foo.ts' > "$CLIP_CONTENT"
  PATH="$FAKE_BIN:$PATH" "$BATS_TEST_DIRNAME/../bin/herdr-open-ref"

  run cat "$NVIM_LOG"
  [ "$output" = "src/foo.ts" ]
}
```

- [ ] **Step 7: Correr el test de integración**

Run: `bats tests/herdr-open-ref.bats`
Expected: `2 tests, 0 failures`

- [ ] **Step 8: Symlink y keybinding**

Agregar a `install.sh`, después de la línea del symlink de
`herdr-worktree-launch`:

```bash
link "$DOTFILES_DIR/bin/herdr-open-ref" "$HOME/.local/bin/herdr-open-ref"
```

Agregar al final de `herdr/config.toml`:

```toml

[[keys.command]]
key = "prefix+o"
type = "pane"
command = "herdr-open-ref"
description = "abrir archivo:línea copiado en nvim"
```

- [ ] **Step 9: Confirmar que `config.toml` sigue siendo TOML válido**

Run: `bats tests/herdr-config.bats`
Expected: sigue en `2 tests, 0 failures`.

- [ ] **Step 10: Commit**

```bash
git add bin/lib/herdr-open-ref-lib.sh bin/herdr-open-ref install.sh herdr/config.toml \
  tests/herdr-open-ref-lib.bats tests/herdr-open-ref.bats
git commit -m "Add herdr-open-ref: open a copied file:line reference in nvim"
```

---

## Task 8: Navegación nvim↔panes con `herdr-splits.nvim`

**Files:**
- Delete: `nvim/lua/user/plugins/smart-splits.lua`
- Create: `nvim/lua/user/plugins/herdr-splits.lua`
- Modify: `herdr/config.toml`
- Test: `tests/nvim-plugin-specs.bats`

**Interfaces:**
- Produces: nada que otras tareas consuman.

- [ ] **Step 1: Borrar el plugin de tmux**

Run: `rm nvim/lua/user/plugins/smart-splits.lua`

- [ ] **Step 2: Crear el plugin spec de herdr-splits.nvim**

```lua
return {
  "lmilojevicc/herdr-splits.nvim",
  cond = vim.env.HERDR_ENV == "1",
  event = "VeryLazy",
  config = function()
    require("herdr-splits").setup({
      default_amount = 0.03,
      neovim_amount = 3,
      at_edge = "wrap",
    })
  end,
  keys = {
    { "<C-h>", function() require("herdr-splits").move_cursor_left() end, desc = "Pane a la izquierda" },
    { "<C-j>", function() require("herdr-splits").move_cursor_down() end, desc = "Pane abajo" },
    { "<C-k>", function() require("herdr-splits").move_cursor_up() end, desc = "Pane arriba" },
    { "<C-l>", function() require("herdr-splits").move_cursor_right() end, desc = "Pane a la derecha" },
    { "<M-h>", function() require("herdr-splits").resize_left() end, desc = "Resize izquierda" },
    { "<M-j>", function() require("herdr-splits").resize_down() end, desc = "Resize abajo" },
    { "<M-k>", function() require("herdr-splits").resize_up() end, desc = "Resize arriba" },
    { "<M-l>", function() require("herdr-splits").resize_right() end, desc = "Resize derecha" },
  },
}
```

- [ ] **Step 3: Agregar los keybindings del lado de herdr**

Agregar al final de `herdr/config.toml`:

```toml

[[keys.command]]
key = "ctrl+h"
type = "plugin_action"
command = "herdr-splits.nav-left"

[[keys.command]]
key = "ctrl+j"
type = "plugin_action"
command = "herdr-splits.nav-down"

[[keys.command]]
key = "ctrl+k"
type = "plugin_action"
command = "herdr-splits.nav-up"

[[keys.command]]
key = "ctrl+l"
type = "plugin_action"
command = "herdr-splits.nav-right"

[[keys.command]]
key = "alt+h"
type = "plugin_action"
command = "herdr-splits.resize-left"

[[keys.command]]
key = "alt+j"
type = "plugin_action"
command = "herdr-splits.resize-down"

[[keys.command]]
key = "alt+k"
type = "plugin_action"
command = "herdr-splits.resize-up"

[[keys.command]]
key = "alt+l"
type = "plugin_action"
command = "herdr-splits.resize-right"
```

- [ ] **Step 4: Escribir el smoke test de sintaxis Lua**

**Corrección (encontrada en review):** nvim no pone en `0` el exit code
cuando un `-c` de la cola falla — imprime el error y sigue con el
siguiente `-c` (acá `qa!`), así que el exit code solo por sí solo
**siempre da 0**, tenga o no errores de sintaxis el archivo (verificado a
mano: un Lua con `SYNTAX ERROR !!!` sale con status 0 igual). Hace falta
además comprobar que la salida no contenga el texto de error de nvim.

```bash
#!/usr/bin/env bats

@test "herdr-splits.lua no tiene errores de sintaxis Lua" {
  run nvim --headless -u NONE -c "luafile $BATS_TEST_DIRNAME/../nvim/lua/user/plugins/herdr-splits.lua" -c "qa!"
  [ "$status" -eq 0 ]
  [[ "$output" != *"Error"* ]]
}
```

- [ ] **Step 5: Correr los tests**

Run: `bats tests/nvim-plugin-specs.bats && bats tests/herdr-config.bats`
Expected: ambos en verde (`1 tests, 0 failures` y `2 tests, 0 failures`).

- [ ] **Step 6: Commit**

```bash
git add nvim/lua/user/plugins/herdr-splits.lua herdr/config.toml tests/nvim-plugin-specs.bats
git rm nvim/lua/user/plugins/smart-splits.lua
git commit -m "Replace smart-splits.nvim with herdr-splits.nvim"
```

---

## Task 9: Bridge nvim→agente con `herdr-agents.nvim`

**Files:**
- Delete: `nvim/lua/user/claude-bridge.lua`
- Delete: `nvim/tests/claude_bridge_spec.lua`
- Create: `nvim/lua/user/herdr-bridge.lua`
- Create: `nvim/tests/herdr_bridge_spec.lua`
- Create: `nvim/lua/user/plugins/herdr-agents.lua`
- Modify: `nvim/lua/user/keymaps.lua`
- Modify: `tests/nvim-plugin-specs.bats`

**Interfaces:**
- Consumes: `bin/lib/herdr-project-lib.sh` no aplica acá — este task es
  puramente nvim.
- Produces: `require("user.herdr-bridge")` con
  `format_reference(relpath, start_line, end_line)`, `send_selection()`,
  `send_current_line()`, `send_file()` — mismas firmas que
  `claude-bridge.lua` tenía, consumidas por `keymaps.lua`.

- [ ] **Step 1: Borrar el módulo y el test viejos**

```bash
rm nvim/lua/user/claude-bridge.lua nvim/tests/claude_bridge_spec.lua
```

- [ ] **Step 2: Crear el plugin spec de herdr-agents.nvim**

```lua
local inside_herdr = vim.env.HERDR_SOCKET_PATH and vim.env.HERDR_SOCKET_PATH ~= ""

return {
  "ctbaum/herdr-agents.nvim",
  cond = inside_herdr,
  lazy = false,
  dependencies = {
    { "coder/claudecode.nvim", dependencies = { "folke/snacks.nvim" } },
    { "ishiooon/codex.nvim", dependencies = { "folke/snacks.nvim" } },
  },
  opts = {
    claude = { enabled = true },
    codex = { enabled = true },
  },
}
```

- [ ] **Step 3: Crear `nvim/lua/user/herdr-bridge.lua`**

Mismo `format_reference` que antes (función pura, sin cambios), pero el
transporte usa la API Lua de `herdr-agents.nvim` en vez de
`tmux send-keys`:

```lua
local M = {}

-- format_reference(relpath, start_line, end_line) -> "@path" | "@path#L5" | "@path#L5-9"
function M.format_reference(relpath, start_line, end_line)
  if start_line == nil then
    return "@" .. relpath
  end
  if end_line == nil or end_line == start_line then
    return string.format("@%s#L%d", relpath, start_line)
  end
  local lo, hi = start_line, end_line
  if lo > hi then
    lo, hi = hi, lo
  end
  return string.format("@%s#L%d-%d", relpath, lo, hi)
end

local function send_to_herdr(text)
  local ok, agents = pcall(require, "herdr-agents")
  if not ok then
    vim.notify("herdr-bridge: herdr-agents.nvim no está disponible", vim.log.levels.WARN)
    return
  end
  agents.send("claude", text .. " ")
end

local function relative_path()
  return vim.fn.fnamemodify(vim.fn.expand("%"), ":.")
end

function M.send_selection()
  local start_line = vim.fn.line("v")
  local end_line = vim.fn.line(".")
  send_to_herdr(M.format_reference(relative_path(), start_line, end_line))
end

function M.send_current_line()
  send_to_herdr(M.format_reference(relative_path(), vim.fn.line(".")))
end

function M.send_file()
  send_to_herdr(M.format_reference(relative_path()))
end

return M
```

- [ ] **Step 4: Crear el test renombrado**

`nvim/tests/herdr_bridge_spec.lua`:

```lua
-- nvim/tests/herdr_bridge_spec.lua
-- Run from nvim/: nvim --headless -u NONE -c "set rtp+=." -c "luafile tests/herdr_bridge_spec.lua"

local M = dofile(vim.fn.getcwd() .. "/lua/user/herdr-bridge.lua")

local failures = 0

local function check(name, got, want)
  if got ~= want then
    print(string.format("FAIL %s: got %q want %q", name, got, want))
    failures = failures + 1
  end
end

check("file only", M.format_reference("src/foo.ts"), "@src/foo.ts")
check("single line", M.format_reference("src/foo.ts", 10), "@src/foo.ts#L10")
check("same start/end", M.format_reference("src/foo.ts", 10, 10), "@src/foo.ts#L10")
check("range", M.format_reference("src/foo.ts", 10, 20), "@src/foo.ts#L10-20")
check("reversed range", M.format_reference("src/foo.ts", 20, 10), "@src/foo.ts#L10-20")

if failures > 0 then
  print(string.format("FALLÓ: %d check(s)", failures))
  os.exit(1)
end
print("OK: todos los tests de herdr-bridge pasaron")
os.exit(0)
```

- [ ] **Step 5: Correr el test**

Run: `cd nvim && nvim --headless -u NONE -c "set rtp+=." -c "luafile tests/herdr_bridge_spec.lua"`
Expected: `OK: todos los tests de herdr-bridge pasaron`

- [ ] **Step 6: Actualizar `keymaps.lua`**

Modify: `nvim/lua/user/keymaps.lua:9` — cambiar
`require("user.claude-bridge")` por `require("user.herdr-bridge")`. El
resto del archivo queda igual:

```lua
local map = vim.keymap.set

map("n", "<leader>e", "<cmd>NvimTreeToggle<cr>", { desc = "Explorador de archivos" })
map("n", "<leader>ff", "<cmd>Telescope find_files<cr>", { desc = "Buscar archivos" })
map("n", "<leader>fg", "<cmd>Telescope live_grep<cr>", { desc = "Buscar texto" })
map("n", "<leader>fb", "<cmd>Telescope buffers<cr>", { desc = "Buffers abiertos" })
map("n", "<leader>fh", "<cmd>Telescope help_tags<cr>", { desc = "Ayuda" })

local bridge = require("user.herdr-bridge")
map("v", "<leader>cs", function() bridge.send_selection() end, { desc = "Agente: enviar selección" })
map("n", "<leader>cl", function() bridge.send_current_line() end, { desc = "Agente: enviar línea" })
map("n", "<leader>cf", function() bridge.send_file() end, { desc = "Agente: enviar archivo" })
```

- [ ] **Step 7: Agregar el smoke test de sintaxis del plugin spec nuevo**

Agregar a `tests/nvim-plugin-specs.bats`:

```bash

@test "herdr-agents.lua no tiene errores de sintaxis Lua" {
  run nvim --headless -u NONE -c "luafile $BATS_TEST_DIRNAME/../nvim/lua/user/plugins/herdr-agents.lua" -c "qa!"
  [ "$status" -eq 0 ]
  [[ "$output" != *"Error"* ]]
}
```

- [ ] **Step 8: Correr todos los tests de nvim**

Run: `bats tests/nvim-plugin-specs.bats && (cd nvim && nvim --headless -u NONE -c "set rtp+=." -c "luafile tests/herdr_bridge_spec.lua")`
Expected: `2 tests, 0 failures` y `OK: todos los tests de herdr-bridge pasaron`

- [ ] **Step 9: Commit**

```bash
git add nvim/lua/user/plugins/herdr-agents.lua nvim/lua/user/herdr-bridge.lua \
  nvim/tests/herdr_bridge_spec.lua nvim/lua/user/keymaps.lua tests/nvim-plugin-specs.bats
git rm nvim/lua/user/claude-bridge.lua nvim/tests/claude_bridge_spec.lua
git commit -m "Replace claude-bridge.lua with herdr-agents.nvim-backed herdr-bridge.lua"
```

---

## Task 10: Actualizar `README.md`

**Files:**
- Modify: `README.md`

**Interfaces:**
- Consumes: comandos/keybindings definidos en las Tasks 1-9 (debe
  reflejarlos con exactitud, no inventar ninguno nuevo).

- [ ] **Step 1: Reescribir `README.md`**

```markdown
# dotfiles

herdr + neovim + WezTerm + Claude Code/Codex/Pi, wired for a keyboard-only,
per-project workflow.

## Setup (fresh machine)

```bash
curl -fsSL https://herdr.dev/install.sh | sh   # herdr itself
./install.sh                                   # symlinks + herdr plugin bootstrap
./packages/install-packages.sh                 # needs sudo, run interactively
./packages/install-tree-sitter-cli.sh          # needed before neovim compiles parsers
./packages/install-neovim.sh
./packages/install-font.sh
herdr integration install claude
herdr integration install codex   # requires the Codex CLI installed separately
herdr integration install pi      # requires the Pi CLI installed separately
```

Then open a new WezTerm window (or run `herdr` from any terminal) and press
`prefix ↑` to pick a project.

`nvim/lazy-lock.json` is committed so plugin versions are reproducible. After
a fresh clone, run `:Lazy restore` in neovim to sync the installed plugins back
to the locked revisions.

## Usage

- `prefix ↑` — pick a project (`herdr-plus` Projects) and launch its
  default layout.
- `herdr worktree create --cwd <repo> --branch <rama>` — new or existing
  branch in an isolated worktree; Worktree Auto-Layout applies the project
  layout automatically once it's ready.
- `herdr-worktree-launch [<repo>]` — interactive fzf picker for
  branch + worktree yes/no, for when you need more control than the
  default Project layout gives you.
- `prefix+1`..`prefix+9` / `prefix+n`/`prefix+p` — jump between tabs
  (one per agent running in the current workspace).
- `Ctrl+h/j/k/l` — move between panes, seamlessly across herdr and neovim
  splits. `Alt+h/j/k/l` resizes.
- `prefix+[` — copy mode (search `/`, select `v`/Space, copy `y`/Enter).
  `prefix+o` opens whatever `archivo:línea` you just copied, in nvim.
- `prefix+r` — toggle the diff + CI panel (`herdr-reviewr`).
- In neovim: `<leader>cs` (visual) sends the selection as `@file#Lx-y` to
  the agent's tab; `<leader>cl` sends the current line; `<leader>cf` sends
  a whole-file reference. None of them press Enter for you.
- Renaming a Claude session (`/rename` mid-session) renames its herdr tab
  to match, automatically (`herdr-claude-session-title`).

## Tests

```bash
bats tests/*.bats
(cd nvim && nvim --headless -u NONE -c "set rtp+=." -c "luafile tests/herdr_bridge_spec.lua")
```
```

- [ ] **Step 2: Confirmar que todos los comandos del README existen de verdad**

Run: `grep -oE '(bin/[a-z-]+|herdr[a-z-]*)' README.md | sort -u`
Expected: cada nombre listado corresponde a un archivo real en `bin/` o a
un subcomando/plugin de herdr mencionado en la spec — revisar a ojo que no
quedó ningún nombre de tmux colado.

- [ ] **Step 3: Commit**

```bash
git add README.md
git commit -m "Update README for the herdr-based workflow"
```

---

## Verificación manual final (post-implementación)

*(la corre el usuario, interactivamente — no un subagente, porque necesita
una sesión real de Claude/Codex y un servidor de herdr corriendo)*

1. `herdr` desde cualquier terminal → `prefix ↑` → elegir `aical`. Confirmar
   que arranca un workspace con un tab `claude` corriendo Claude.
2. Dentro de Claude, `/rename test-rename`. Confirmar que el tab se
   renombra solo (puede demorar un instante, corre por hook).
3. `herdr-worktree-launch ~/Projects/aical` eligiendo "Sí" (worktree) +
   "+ Nueva rama" con un nombre descartable. Confirmar que
   `herdr worktree create` corrió y que Worktree Auto-Layout levantó el
   tab `claude` en el workspace nuevo.
4. Limpiar el worktree descartable:
   `git -C ~/Projects/aical worktree remove .herdr/worktrees/<nombre>`
   (confirmar la ruta real con `herdr worktree list --cwd ~/Projects/aical`,
   puede no coincidir con el patrón viejo de Claude).
5. `herdr-worktree-launch ~/Projects/aical` eligiendo "No" + una rama
   existente distinta a la actual. Confirmar que hizo `git checkout` real
   en el checkout principal — volver a la rama original al terminar.
6. En nvim dentro de ese workspace: abrir un archivo, seleccionar líneas,
   `<leader>cs`. Cambiar al tab del agente (`Ctrl+l` o `prefix+1`) y
   confirmar que la referencia `@aical/...#Lx-y` está en el prompt, sin
   enviarse sola.
7. En el tab del agente, `prefix+[` para copy-mode, buscar una mención de
   archivo con `/`, seleccionar `archivo:línea` con `v`+movimiento, `y`
   para copiar. Confirmar con `wl-paste` que el texto quedó en el
   portapapeles del sistema (si no, ver la nota en la spec sobre
   configurar el copy-on-yank). Luego `prefix+o` y confirmar que nvim abre
   ese archivo en la línea correcta.
8. `prefix+r` para abrir `herdr-reviewr`. Confirmar que muestra el diff de
   archivos modificados y, si el repo tiene un PR abierto, el estado de
   CI.
9. `Ctrl+h/j/k/l` cruzando de nvim a panes de herdr y viceversa; `Alt+hjkl`
   para resize.
10. Abrir un segundo agente (`codex`) en el mismo workspace (nuevo tab
    manual, `prefix+c`, correr `codex`). Confirmar `prefix+1`/`prefix+2`
    saltan entre Claude y Codex.
