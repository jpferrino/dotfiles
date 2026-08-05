# dotfiles

herdr + neovim + WezTerm + Claude Code/Codex/Pi, wired for a keyboard-only,
per-project workflow.

Soporta **Linux (apt)** y **macOS (Homebrew)**, en x86_64 y arm64. La shell no
importa: los scripts se ejecutan con `bash` explícito y el único cambio
persistente que hacen es agregar el PATH a `~/.zshrc` y `~/.bashrc`.

---

## Instalación asistida por agente

Esta sección es un runbook: los pasos van en orden, cada uno dice qué hace,
qué necesita del humano y cómo verificar que salió bien. **Si un paso falla, no
sigas al siguiente** — casi todos los pasos posteriores dependen del anterior.

### Contexto para el agente

- Los scripts son **idempotentes**: re-correrlos es seguro.
- `install.sh` **no** instala paquetes del sistema ni herdr. Corré los pasos
  en orden.
- Las cuentas (GitHub, Claude, Codex) son por máquina y las pone el humano.
  El agente no puede completar los pasos marcados 👤 y tiene que pedírselos.
- Los mensajes de los scripts están en español; el resumen final de
  `install-packages.sh` lista cada herramienta como ruta o `FALTA`.

### Paso 0 — Prerrequisitos 👤

| Requisito | Linux | macOS |
|---|---|---|
| Gestor de paquetes | `apt-get` (Debian/Ubuntu/Pop!_OS) | Homebrew — instalar antes |
| `sudo` | sí, con contraseña interactiva | no hace falta |

En macOS, si `brew` no existe, el humano lo instala:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

### Paso 1 — herdr

```bash
curl -fsSL https://herdr.dev/install.sh | sh
```

Verificar: `herdr --version`.

### Paso 2 — Paquetes del sistema y toolchains

```bash
./packages/install-packages.sh
```

👤 En Linux pide contraseña de sudo. En macOS corre sin interacción.

Instala lo de uso diario (`rg`, `fd`, `fzf`, `bats`, `git`, `gh`, WezTerm) **y
los toolchains que los plugins de herdr necesitan para compilarse**:

| Toolchain | Lo necesita |
|---|---|
| Go | `usagebar` (herdr-agent-usage) |
| Rust / cargo | `herdr-navigator`, `herdr-file-viewer` |
| Bun | `gh-pr` |
| Python 3 | `termscope`, `claude-session-title` |

Verificar: el resumen final no debe decir `FALTA` en ninguna línea. Si alguna
falta, instalarla a mano antes de seguir — el paso 5 la va a necesitar.

### Paso 3 — PATH

```bash
./packages/ensure-path.sh
```

Agrega `~/.local/bin`, `~/.cargo/bin` y `~/.bun/bin` al PATH en `~/.zshrc` y
`~/.bashrc`. Ninguno de los tres está en el PATH por defecto, ni en zsh (macOS)
ni en la mayoría de las distros.

**El agente tiene que abrir una shell nueva acá**, o exportar el PATH a mano
para el resto de la sesión:

```bash
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$HOME/.bun/bin:$PATH"
```

Verificar: `command -v cargo bun` responde.

### Paso 4 — neovim, tree-sitter y fuentes

```bash
./packages/install-tree-sitter-cli.sh   # antes de neovim: compila los parsers
./packages/install-neovim.sh
./packages/install-font.sh
```

Los tres detectan OS + arquitectura y bajan el binario correcto. En macOS
limpian el atributo de cuarentena, si no Gatekeeper mata el binario en el
primer uso.

Verificar: `nvim --version | head -1` y `tree-sitter --version`.

### Paso 5 — Symlinks de configuración y plugins de herdr

```bash
./install.sh
```

Linkea `nvim/`, `wezterm/`, `herdr/config.toml`, los scripts de `bin/` y los
layouts de `herdr-plus/`; después instala los 12 plugins de herdr. Si un
archivo real ya existe en el destino, lo mueve a `.backup-<timestamp>` antes de
linkear.

El script hace un preflight: corta si falta `herdr`, `git` o `curl`, y avisa
(sin cortar) si falta algún toolchain del paso 2.

Verificar: `herdr plugin list` muestra 12 plugins en `enabled`.

### Paso 6 — Cuentas 👤

Estos pasos son por máquina y los tiene que hacer el humano — el agente no
puede autenticar en el navegador.

```bash
gh auth login                       # lo necesita el plugin gh-pr
herdr integration install claude
herdr integration install codex     # requiere el Codex CLI instalado aparte
herdr integration install pi        # requiere el Pi CLI instalado aparte
```

### Paso 7 — Plugins de neovim

```bash
nvim --headless "+Lazy! restore" +qa
```

`nvim/lazy-lock.json` está commiteado para que las versiones sean
reproducibles; `restore` sincroniza lo instalado con esos revisiones.

### Paso 8 — Layouts de proyecto ✏️

`herdr-plus/projects/*.toml` apunta a rutas de **esta** máquina
(`~/Projects/aical`, `~/Projects/dotfiles`). En una máquina nueva hay que
editarlos, borrarlos o agregar los propios. Los symlinks del paso 5 ya apuntan
al directorio, así que los cambios toman efecto sin reinstalar.

### Verificación final

```bash
bats tests/*.bats
herdr plugin list
```

Abrir una ventana nueva de WezTerm (o correr `herdr`) y apretar `prefix ↑`
para elegir un proyecto. El prefix es `Ctrl+Space`.

---

## Seguridad de los plugins

`herdr plugin install` corre código sin sandbox ni firma, con los permisos
completos del usuario, disparado automáticamente por eventos normales de uso
(`workspace.created`, `tab.focused`, etc.) — no hace falta invocar nada para
que un plugin instalado corra. Por eso `install.sh` pinea cada plugin a un
**commit revisado** (`--ref <sha>`) en vez de instalar la rama default.

Los 12 se auditaron línea por línea (manifiesto, todo el código fuente
referenciado, dependencias de build) el 2026-08-05, en los commits que
`install.sh` fija hoy. Resultado: **12/12 sin hallazgos** — sin red no
declarada, sin lectura de credenciales (SSH, cloud, `gh`, cookies) fuera de lo
que cada plugin dice hacer, sin inyección de shell explotable, sin
dependencias sospechosas, sin blobs ofuscados.

| Plugin | Repo | Nota |
|---|---|---|
| herdr-plus | cloudmanic/herdr-plus | — |
| herdr-reviewr | persiyanov/herdr-reviewr | — |
| herdr-splits | lmilojevicc/herdr-splits.nvim | — |
| herdr-automatic-rename | qu8n/herdr-automatic-rename | — |
| herdr-last-workspace | third774/herdr-last-workspace | — |
| herdr-file-viewer | smarzban/herdr-file-viewer | verifica sha256 del binario antes de instalarlo |
| termscope | iurysza/termscope | — |
| herdr-command-palette | JanTvrdik/herdr-command-palette | — |
| herdr-navigator | thanhdat77/herdr-navigator | — |
| gh-pr | wyattjoh/herdr-plugin-gh-pr | el token de GitHub nunca lo toca el plugin — lo maneja `gh` |
| usagebar | senna-lang/herdr-agent-usage | mayor superficie: lee auth de Codex/Grok/OpenCode y (en macOS) cookies de Chromium vía Keychain para leer límites de uso — todo se manda solo al endpoint propio de cada proveedor, nunca a un tercero. `run-setup.sh` no verifica checksum del binario (a diferencia de reviewr/file-viewer) |
| claude-session-title | bcihanc/herdr-claude-session-title | instala un hook en Claude Code; solo manda el título de sesión por socket Unix local, nunca por red |

**Al actualizar un plugin**: no alcanza con correr `herdr plugin install <repo>
--ref <sha-nuevo> --yes` a mano — primero revisar el diff del repo entre el
sha viejo y el nuevo, porque el pin sólo protege contra cambios que *no*
revisaste todavía.

---

## Keybindings

Prefix: **`Ctrl+Space`**. La fuente de verdad es `herdr/config.toml`.

### Proyectos y workspaces

| Tecla | Acción |
|---|---|
| `prefix ↑` | elegir proyecto y lanzar su layout (`herdr-plus`) |
| `prefix+a` | quick actions de `herdr-plus` |
| `prefix+ctrl+y` | nuevo workspace |
| `prefix+ctrl+u` | renombrar workspace |
| `prefix+ctrl+i` | cerrar workspace |
| `prefix+space` | volver al último workspace (`last-workspace`) |
| `prefix+1..9` | saltar a workspace N directo |
| `prefix+ctrl+r` | recargar config |

### Worktrees

| Tecla | Acción |
|---|---|
| `prefix+y` | nuevo worktree |
| `prefix+u` | abrir worktree existente |
| `prefix+i` | eliminar worktree — **destructivo, sin confirmación** |

También: `herdr worktree create --cwd <repo> --branch <rama>` desde la
terminal; el Worktree Auto-Layout aplica el layout del proyecto solo. Y
`herdr-worktree-launch [<repo>]` es un picker fzf de rama + worktree sí/no,
para cuando hace falta más control que el layout por defecto.

### Tabs

| Tecla | Acción |
|---|---|
| `prefix+n` | nueva tab |
| `prefix+ctrl+n` | renombrar tab |
| `prefix+m` | tab anterior |
| `prefix+ctrl+x` | cerrar tab |
| `prefix+shift+1..9` | saltar a tab N directo |
| `prefix+alt+1..9` | saltar a un agente por número |

Las tabs se renombran solas con su proceso en foreground (`nvim`, `claude`) y
llevan prefijo `[N]` (`herdr-automatic-rename`). El prompt de "nombrá esta tab"
está desactivado (`prompt_new_tab_name = false`).

### Panes

| Tecla | Acción |
|---|---|
| `Ctrl+h/j/k/l` | mover entre panes, atraviesa herdr y splits de neovim |
| `prefix+h/j/k/l` | redimensionar el pane |

Los binds nativos de foco y resize de herdr están vacíos a propósito:
`herdr-splits` los reemplaza para que el movimiento sea continuo con neovim.

### Herramientas

| Tecla | Acción |
|---|---|
| `prefix+p` | paleta de comandos: cualquier acción de cualquier plugin |
| `prefix+t` | buscador unificado — workspaces, agentes, sesiones, proyectos, dirs |
| `prefix+r` | panel de diff + CI (`reviewr`) |
| `prefix+f` | abrir los archivos visibles en pantalla, en un picker (`termscope`) |
| `prefix+ctrl+f` | ídem para los links visibles |
| `prefix+ctrl+e` | visor de archivos/diff/markdown, en split (`file-viewer`) |
| `prefix+;` | ídem en tab completa |
| `prefix+c` | abrir el PR de la rama actual en el navegador (`gh-pr`) |
| `prefix+d` | panel de límites de uso de los agentes (`usagebar`) |
| `prefix+shift+space` | refrescar los medidores de uso |
| `prefix+[` | copy mode (buscar `/`, seleccionar `v`/Espacio, copiar `y`/Enter) |
| `prefix+ctrl+o` | abrir en nvim el `archivo:línea` que acabás de copiar |

`gh-pr` agrega el token `$pr` a la fila de branch del sidebar; `usagebar`
agrega las filas `$limit` y `$context` al sidebar de agentes.

`prefix+ctrl+o` lee el portapapeles con la herramienta que haya:
`wl-paste` (Wayland), `pbpaste` (macOS), `xclip` o `xsel` (X11).

### neovim

| Tecla | Acción |
|---|---|
| `<leader>cs` | (visual) mandar la selección como `@file#Lx-y` a la tab del agente |
| `<leader>cl` | mandar la línea actual |
| `<leader>cf` | mandar una referencia al archivo entero |
| `<leader>ff` / `fg` / `fb` / `fh` | Telescope: archivos, grep, buffers, help |
| `<leader>e` | toggle del árbol de archivos |
| `<leader>xx` | panel Trouble con los diagnostics del workspace |
| `<leader>xX` | ídem limitado al buffer actual |
| `<leader>mp` | preview de markdown en el navegador, con reload |
| `<leader>rn` | rename via LSP |

Ninguno de los `<leader>c*` aprieta Enter por vos.

Los markdown (planes y docs escritos por agentes) se renderizan solos en
neovim — headers, checkboxes, code fences, tablas (`render-markdown.nvim`).
Los bloques mermaid ahí no se dibujan como diagramas; `<leader>mp` sí.

Renombrar una sesión de Claude (`/rename` a mitad de sesión) renombra su tab de
herdr en automático (`herdr-claude-session-title`).

---

## Tests

```bash
bats tests/*.bats
(cd nvim && nvim --headless -u NONE -c "set rtp+=." -c "luafile tests/herdr_bridge_spec.lua")
```

Los scripts de shell y los tests están escritos para **bash 3.2**, que es lo
que trae macOS en `/bin/bash`. Nada de `mapfile`, arrays asociativos ni
`readlink -f`.
