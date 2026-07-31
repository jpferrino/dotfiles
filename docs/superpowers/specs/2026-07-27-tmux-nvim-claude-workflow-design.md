# tmux + neovim + Claude workflow — diseño

> **Deprecado:** reemplazado por [2026-07-30-herdr-migration-design.md](2026-07-30-herdr-migration-design.md) — este documento describe la arquitectura de tmux, ya retirada.

**Fecha:** 2026-07-27
**Repo:** `~/Projects/dotfiles`

## Objetivo

Un flujo de trabajo 100% manejable por teclado para arrancar y moverse entre
sesiones de Claude Code por proyecto, con neovim y una terminal integrados en
el mismo layout de tmux, y una forma rápida de pasarle referencias de código
desde neovim a Claude.

## Contexto del entorno

- Pop!_OS 24.04 (COSMIC, Wayland). apt como gestor de paquetes.
- tmux 3.4 y neovim 0.9.5 instalados, sin configurar. neovim se actualiza
  aparte (ver más abajo) porque 0.9.5 es viejo para el ecosistema de plugins
  actual.
- Sin fzf/ripgrep/fd/wl-clipboard instalados; sin terminal GPU-accelerated
  (solo xterm/cosmic-term).
- `~/Projects/aical` es hoy el único repo — TypeScript + React Native/Expo +
  Supabase.
- Claude Code CLI 2.1.220 ya instalado (`~/.local/bin/claude`), con soporte
  nativo de worktrees (`--worktree`/`-w`) y nombre de sesión (`-n`/`--name`).

## Arquitectura

**Una sesión de tmux = un proyecto.** Dentro, una window con 3 panes:

```
+-----------+-------------+
|           |             |
|           |    nvim     |
|           |             |
|  claude   +-------------+
|           |             |
|           |  terminal   |
|           |             |
+-----------+-------------+
```

Cambiar de proyecto = cambiar de sesión de tmux (`prefix+s` nativo, o
`prefix+F` de tmux-fzf). Agrupar ventanas de un proyecto sale gratis: viven
todas en la misma sesión. El nombre de la sesión de tmux (el "grupo") se
mantiene sincronizado automáticamente con el nombre de la sesión de Claude
(ver "Sincronización de nombres" más abajo).

## Herramientas a instalar

| Herramienta | Vía | Notas |
|---|---|---|
| ripgrep, fd-find, fzf | apt | `fd-find` instala el binario como `fdfind`; symlinkear a `fd` |
| wl-clipboard | apt | portapapeles del sistema en Wayland, usado por tmux-yank y nvim |
| Nerd Font (JetBrainsMono Nerd Font) | descarga manual + fontconfig | íconos en nvim/tmux |
| neovim actualizado (>=0.10) | binario prebuilt de GitHub releases en `~/.local/bin` | no pisa el paquete apt (0.9.5), fácil de actualizar después |
| WezTerm | Flatpak (`flathub org.wezfurlong.wezterm`) | sin paquete apt nativo en Pop!_OS |

## El script `tmux-project`

Ubicación: `~/.local/bin/tmux-project` (symlink al repo de dotfiles). Uso:
`tmux-project` (picker completo) o `tmux-project <carpeta>` (salta el picker
de carpeta).

### Flujo

1. **Resolver carpeta destino.** Si no se pasó por argumento: `fzf` sobre el
   primer nivel de `~/Projects/*` + `$HOME` como opción fija al final.
2. **Nombre de sesión.** Prompt (`read -p`) pidiendo un nombre; si se deja
   vacío, default = nombre de carpeta (+ sufijo de rama si hay worktree).
3. **Si la carpeta no es un repo git** → modo "plano": se saltan las
   preguntas de rama/worktree, se va directo al layout.
4. **Si es un repo git** → `fzf` pregunta:
   - Rama: nueva / existente (lista de `git branch -a`) / quedarse en la
     actual.
   - Worktree: sí/no.
   - Combinaciones:
     - **Worktree + rama nueva** → usa la función nativa
       `claude --worktree <nombre> -n "<nombre-sesión>"`. Claude crea
       `.claude/worktrees/<nombre>/` sobre una rama nueva
       `worktree-<nombre>`, con su propio manejo de locks, hooks y
       `.worktreeinclude`. El path del worktree es predecible de antemano
       (`$REPO/.claude/worktrees/<nombre>/`), así que los panes de nvim y
       terminal pueden apuntar ahí desde el vamos.
     - **Worktree + rama existente** → la función nativa no soporta ramas
       existentes, así que el script hace
       `git worktree add $REPO/.claude/worktrees/<slug> <rama-existente>`
       él mismo, y adentro corre `claude -n "<nombre-sesión>"` (sin `-w`).
     - **Sin worktree** → se queda en el repo principal; si se eligió una
       rama existente distinta a la actual, `git checkout <rama>` antes de
       arrancar.
5. **Sesión de tmux.** Nombre = el nombre de sesión sanitizado para tmux
   (sin `.` ni `:`). Si ya existe una sesión con ese nombre, se reengancha en
   vez de crear una nueva.
6. **Layout.** `split-window -h` (claude | columna derecha) y
   `split-window -v` en el pane derecho (nvim / terminal). El pane de Claude
   se marca con la pane user option `@role=claude` (para el bridge de nvim y
   el hook de rename).
   - Pane izquierdo: `cd` al repo (o al worktree si ya existe) y corre
     `claude` con los flags correspondientes.
   - Panes de nvim y terminal: si el directorio depende de que Claude termine
     de crear el worktree, esperan en un loop corto (`until [ -d "$DIR" ]; do
     sleep 0.2; done`) antes de entrar.
7. **Attach.** `tmux attach -t <sesión>` (o `switch-client` si ya se está
   dentro de tmux).

## Sincronización de nombres (Claude ↔ tmux)

`claude -n <nombre>` fija el nombre al arrancar y actualiza el título de la
terminal (secuencia OSC). `/rename <nombre>` dentro de la sesión hace lo
mismo en caliente.

**Corrección (encontrada durante la implementación):** tmux no tiene un
hook que dispare cuando cambia el título de un pane — `pane-title-changed`
no existe (verificado contra `man tmux` en tmux 3.4 y contra el CHANGES de
tmux upstream). El mecanismo real usa `status-interval` (la misma técnica
que ya usa `tmux-continuum` para su autosave periódico): un script chico
corre en cada refresco de la status bar y renombra la sesión si el título
del pane con `@role=claude` cambió desde la última vez. Es polling, no
push, pero con `status-interval 2` el retraso es imperceptible.

```tmux
set -g status-interval 2
set -g status-right '#(~/.local/bin/tmux-project-sync-claude-name "#{session_name}")#[default]'
```

Resultado: renombrar la sesión de Claude (al arrancar o con `/rename`)
renombra sola la sesión de tmux en un plazo de hasta 2 segundos — el
"grupo" queda sincronizado sin intervención manual.

## Config de tmux (`~/.tmux.conf`)

- Prefix: `Ctrl+b` (default, sin remapear).
- Plugin manager: TPM (`~/.tmux/plugins/tpm`).
- Plugins: `tmux-sensible`, `tmux-resurrect` + `tmux-continuum` (persistencia
  de sesiones entre reinicios), `tmux-yank` (portapapeles vía
  wl-clipboard), `tmux-fzf` (popup fuzzy de sesiones/ventanas/panes,
  `prefix+F`), `catppuccin/tmux` (status bar con el nombre de sesión
  visible).
- Ajustes: `escape-time 10` (crítico para nvim), `base-index 1`,
  `renumber-windows on`, `mouse on`, `focus-events on`,
  `default-terminal "tmux-256color"` + `terminal-overrides` para true color,
  `mode-keys vi` en copy-mode.
- Navegación de panes `Ctrl+h/j/k/l` compartida con nvim vía detección
  "is_vim" (mitad tmux del bridge con `smart-splits.nvim`).

## Config de neovim (`~/.config/nvim/`)

Plugin manager: `lazy.nvim`. Alcance elegido: **navegación + búsqueda + LSP
completo**.

**Navegación y búsqueda:**
- `telescope.nvim` + `telescope-fzf-native.nvim` — archivos (`<leader>ff`),
  grep en vivo (`<leader>fg`), buffers, símbolos LSP.
- `nvim-tree.lua` — explorador de archivos (`<leader>e`).
- `flash.nvim` — salto a cualquier punto visible del texto.
- `nvim-treesitter` — resaltado, text objects, selección incremental.
- `smart-splits.nvim` — navegación de splits nvim ↔ panes tmux con las
  mismas teclas.

**LSP y completado:**
- `mason.nvim` + `mason-lspconfig.nvim` + `nvim-lspconfig`.
- `blink.cmp` — autocompletado.
- `conform.nvim` — format on save.
- `gitsigns.nvim` — hunks/blame en el gutter.
- Servers pre-declarados en Mason (según el stack de `aical/app`): `ts_ls`,
  `eslint`, `jsonls`, `bashls`, `lua_ls`. El resto, a demanda con `:Mason`.

**Calidad de vida:** `which-key.nvim`, `lualine.nvim`, `catppuccin.nvim`
(colorscheme, coherente con el theme de tmux).

## Puente nvim → Claude

Módulo propio (no plugin de terceros): `lua/user/claude-bridge.lua`. Ubica
el pane de Claude de la sesión actual buscando `@role=claude` vía
`tmux list-panes -F "#{pane_id} #{@role}"`.

Keymaps bajo `<leader>c` (con entrada en which-key):
- `<leader>cs` (visual) — arma `@ruta/relativa/archivo.ts#L10-20` a partir de
  la selección y lo manda con `tmux send-keys -l` al pane de Claude, **sin
  apretar Enter**.
- `<leader>cl` (normal) — igual pero con la línea actual (`#L42`).
- `<leader>cf` (normal) — referencia al archivo completo, sin rango.

El foco se queda en nvim después de enviar (para poder encadenar varias
referencias antes de cambiar de pane manualmente). Si nvim no corre dentro de
tmux, o no hay pane `@role=claude` en la sesión, avisa con un mensaje en vez
de fallar en silencio.

## WezTerm (`~/.config/wezterm/wezterm.lua`)

- Instalación vía Flatpak.
- Fuente: el Nerd Font instalado, ligatures activas, true color (default).
- `enable_tab_bar = false` — tmux ya maneja status bar y sesiones/ventanas,
  evita redundancia visual.
- Keybind adicional (ej. `Super+P`) para abrir una ventana nueva de WezTerm
  directo con `tmux-project` como comando.

## Organización del repo de dotfiles

```
~/Projects/dotfiles/
├── tmux/tmux.conf              → symlink ~/.tmux.conf
├── nvim/                       → symlink ~/.config/nvim
├── wezterm/wezterm.lua         → symlink ~/.config/wezterm/wezterm.lua
├── bin/tmux-project             → symlink ~/.local/bin/tmux-project
└── docs/superpowers/specs/     → specs de superpowers
```

## Verificación

1. Paquetes instalados con las versiones esperadas (`rg`, `fd`, `fzf`,
   `wl-clipboard`, nvim actualizado, WezTerm).
2. tmux: plugins de TPM instalados, status bar con theme y nombre de sesión
   visibles, `escape-time` bajo, navegación `Ctrl+hjkl` entre panes.
3. nvim: `lazy.nvim` instala todo sin errores, `:checkhealth` limpio,
   LSP/completado funcionando en un archivo de `aical/app`.
4. `tmux-project` probado contra `aical` en los 3 modos: sin worktree,
   worktree con rama nueva (nativo), worktree con rama existente (manual) —
   confirmando que los panes de nvim/terminal esperan correctamente a que
   exista el directorio.
5. Hook de rename: `/rename` dentro de Claude cambia el nombre de la sesión
   de tmux en vivo.
6. Puente nvim→Claude: seleccionar texto y mandar la referencia, confirmar
   que llega al prompt de Claude sin enviarse sola.
7. `smart-splits.nvim` cruzando de nvim a panes de tmux y viceversa con las
   mismas teclas.

## Fuera de alcance (por ahora)

- Ramas existentes combinadas con la lógica nativa de worktree de Claude (no
  soportado por el CLI; se resuelve con `git worktree add` manual, ver
  arriba).
- Integración con otros agentes además de Claude Code (el diseño deja el
  script y el layout genéricos, pero el bridge de nvim y el hook de rename
  son específicos de Claude por ahora).
- Automatizar la instalación de language servers por proyecto más allá de
  los pre-declarados para `aical`.
