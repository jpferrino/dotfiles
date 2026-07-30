# Migración de tmux a herdr — diseño

**Fecha:** 2026-07-30
**Repo:** `~/Projects/dotfiles`
**Reemplaza a:** `docs/superpowers/specs/2026-07-27-tmux-nvim-claude-workflow-design.md` (tmux queda completamente deprecado)

## Objetivo

Reemplazar tmux por [herdr](https://herdr.dev) como multiplexor de terminal para
trabajar con agentes de código (Claude Code, Codex, Pi), manteniendo y
mejorando todo lo que se construyó para tmux: layout por proyecto, bridge
nvim↔agente, navegación por teclado, y sumando capacidades que tmux no tenía
de forma nativa (estado de agentes visible globalmente, panel de diff/CI
siempre disponible, manejo nativo de worktrees).

Este documento se decidió por interrogatorio guiado (skill `grilling`) en vez
de brainstorming libre — cada decisión de abajo fue puesta explícitamente al
usuario, con recomendación, y confirmada una por una.

## Por qué reemplazar tmux

herdr es un multiplexor de terminal pensado específicamente para agentes de
código: paneles reales (no una capa encima de tmux), estado de agente
(`working`/`blocked`/`done`/`idle`) visible en un sidebar global sin entrar a
cada sesión, integraciones nativas con Claude Code/Codex/Pi/OpenCode, API de
control por socket, y un ecosistema de plugins públicos (`herdr-plugin` topic
en GitHub) que ya cubre gran parte de lo que tuvimos que construir a mano
para tmux (rename-sync, navegación nvim↔panes, panel de diff).

**Decisión:** reemplazo completo y directo. No se mantiene tmux en paralelo
— si algo no convence, el rollback es un `git checkout` del commit anterior
en este mismo repo.

## Arquitectura

### Mapeo proyecto → workspace

Un **workspace** de herdr = un proyecto activo (repo, o repo+worktree si se
eligió worktree al lanzar) — el mismo mapeo 1:1 que tenía "una sesión de
tmux = un proyecto".

### Layout dentro de un workspace

- **Un tab por agente.** Si en un workspace corren Claude y Codex a la vez,
  cada uno vive en su propio tab (no en paneles combinados) — los tabs se
  ven de a uno, los paneles se ven todos juntos, y para "todos los agentes
  de este proyecto" alcanza con poder saltar rápido entre tabs.
- Los tabs de agente se nombran explícitamente por agente al crearlos
  (`claude`, `codex`, no por posición) — así `prefix+1`/`prefix+2` no
  cambian de significado según el orden de apertura.
- Alternar entre tabs: `prefix+1`..`prefix+9` (directo por número) o
  `prefix+n`/`prefix+p` (cíclico).
- **nvim/terminal como panel dentro del tab de agente** (no un tab propio):
  **decisión pausada** — se define en la práctica una vez migrado. La
  opción evaluada es un comando custom `type = "pane"` (zoomed: pantalla
  completa mientras está abierto, cierra solo al salir del comando) para
  `nvim` y para una terminal, bindeados con una tecla cada uno.

### Nombres: workspace vs. tabs de agente

El nombre del **workspace** lo fija el launcher al crearlo (repo+branch, ej.
`aical/feature-x`) y **no** se sincroniza con el nombre de sesión de ningún
agente individual — sería ambiguo con varios agentes por workspace. En
cambio, cada **tab de agente** se renombra con el nombre de sesión de ESE
agente puntual, vía el plugin `bcihanc/herdr-claude-session-title`.

**Corrección (encontrada al escribir el plan):** durante la interview se
había confirmado `qu8n/herdr-automatic-rename` para esto, pero ese plugin
solo muestra el proceso en primer plano de cada tab (`nvim`/`claude`/`zsh`)
+ un prefijo `[N]` de numeración — no lee el nombre puesto con `/rename`.
El plugin correcto es `bcihanc/herdr-claude-session-title`: registra un
hook con Claude Code (`SessionStart`/`UserPromptSubmit`/`Stop`, vía
`~/.claude/settings.json`) que lee el título custom del transcript de la
sesión y lo reporta al servidor de herdr como metadata del pane. Requiere
herdr >= 0.7.0 y `python3` en el PATH. `qu8n/herdr-automatic-rename` queda
descartado — la numeración 1-9 para saltar entre tabs ya funciona nativa
(`prefix+1..9`) sin necesitar ningún plugin.

### Subagentes internos (Task tool de Claude Code)

No se ven discriminados en el sidebar de herdr — herdr detecta agentes a
nivel de pane de terminal real, y los subagentes de Claude Code corren como
llamadas a herramientas dentro del mismo proceso, sin abrir un pane nuevo.
Esto no es una limitación de herdr sino del propio Claude Code (ni su UI
nativa desglosa por subagente). Se acepta como está, fuera de alcance
resolverlo.

## Herramientas a instalar

| Herramienta | Vía | Notas |
|---|---|---|
| herdr | `curl -fsSL https://herdr.dev/install.sh \| sh` | ya instalado en esta máquina (`~/.local/bin/herdr`, v0.7.5) |
| herdr-plus | `herdr plugin install cloudmanic/herdr-plus` | Projects + Worktree Auto-Layout + Quick Actions |
| herdr-reviewr | `herdr plugin install persiyanov/herdr-reviewr` | panel de diff + CI, ver abajo |
| herdr-splits.nvim (lado herdr) | `herdr plugin install lmilojevicc/herdr-splits.nvim` | navegación nvim↔panes |
| herdr-claude-session-title | `herdr plugin install bcihanc/herdr-claude-session-title` + `herdr plugin action invoke bcihanc.claude-session-title.install` | rename-sync de tabs (requiere `python3`) |
| Codex CLI | pendiente de instalar | integración `herdr integration install codex` |
| Pi CLI | pendiente de instalar | integración `herdr integration install pi` |
| `gh` CLI (autenticado) | apt / instalación existente a confirmar | requerido por herdr-reviewr para leer CI checks |
| `ctbaum/herdr-agents.nvim` (plugin nvim) | lazy.nvim | bridge nvim→agente, reemplaza `claude-bridge.lua`; depende de `coder/claudecode.nvim`, `ishiooon/codex.nvim` y `folke/snacks.nvim` |
| `lmilojevicc/herdr-splits.nvim` (plugin nvim) | lazy.nvim | navegación, reemplaza `smart-splits.nvim` |

Integraciones de agente a instalar: `herdr integration install claude`,
`codex`, `pi`.

## El launcher (reemplazo de `tmux-project`)

Se descarta reimplementar `tmux-project` contra el socket API de herdr desde
cero. En su lugar:

1. **`herdr-plus` Projects** — un archivo TOML declarativo por repo que se
   usa habitualmente (`aical`, `dotfiles`, etc.), en
   `~/.config/herdr-plus/projects/`, definiendo el layout de tabs por
   defecto para ese repo (tab por agente, comando de arranque). Se lanza
   con el picker fuzzy nativo (`prefix ↑`).
2. **`herdr-plus` Worktree Auto-Layout** — mismo tipo de archivo TOML pero
   en `~/.config/herdr-plus/worktrees/`, enganchado a los eventos
   `worktree.created`/`worktree.opened`: aplica el layout automáticamente
   cuando se crea o abre un worktree.
3. **Wrapper propio chico** (nuevo script, reemplaza la lógica de branch/
   worktree de `resolve_launch_plan`) — solo resuelve lo que herdr no
   cubre por teclado: un picker fzf sobre `git branch -a` (rama existente
   o nueva) y sí/no worktree, que termina en:
   - Con worktree: `herdr worktree create --cwd <repo> --branch <elegida>
     [--label <nombre>]` — maneja rama nueva y existente
     **transparentemente** (`"If --branch names an existing local branch,
     Herdr checks it out; otherwise it creates the branch from --base or
     HEAD"`), a diferencia del `--worktree` nativo de Claude Code que solo
     servía para ramas nuevas. Esto elimina la lógica de 4 combinaciones
     que tuvimos que armar a mano para tmux.
   - Sin worktree: `git checkout <rama>` en el repo principal (si se eligió
     una rama existente distinta a la actual) + `herdr workspace create
     --cwd <repo> --label <nombre>`.

No hay picker fuzzy nativo por teclado para elegir rama en herdr ni en
herdr-plus (solo un diálogo con click derecho, descartado por no ser
100% teclado) — de ahí que el wrapper siga siendo necesario para ese paso
puntual.

## Abrir un archivo mencionado por el agente (solo teclado)

herdr tiene **copy mode** nativo (`prefix+[`), equivalente a tmux
copy-mode: navegación `h/j/k/l`/`w/b/e`/`{`/`}`, búsqueda `/`/`?` +
`n`/`N`, selección `v`/`Space`, copiar `y`/`Enter`. No pausa el pane — el
output sigue llegando.

Flujo:
1. `prefix+[` en el tab del agente.
2. `/nombre-de-archivo` para saltar a la mención.
3. `v` + movimiento para seleccionar `archivo:línea`, `y` para copiar.
4. Un keybinding propio (a definir, ej. `prefix+o`) que lee el portapapeles
   del sistema (`wl-paste`), separa `archivo:línea` si viene con `:`, y
   abre `nvim +<línea> <archivo>` en un pane `type = "pane"` (zoomed).

**Pendiente de verificar en la implementación:** si el `y` de copy-mode ya
escribe al portapapeles del sistema (Wayland) automáticamente, o si hace
falta un paso extra — no está documentado, se confirma empíricamente
(`wl-paste` después de un `y`).

### Fuera de alcance: versión "automágica"

Un plugin propio que lea el scrollback del pane (`pane.read` por socket
API), detecte referencias `archivo:línea` con regex, y ofrezca un picker
fuzzy para abrir directo sin necesidad de seleccionar el texto vos mismo.
Es viable con la API de plugins de herdr (hooks de eventos, paneles
`popup`/`split`/`zoomed`, `HERDR_PLUGIN_CONTEXT_JSON`), pero no hay nada
publicado que lo haga y es trabajo de desarrollo propio no trivial. Se
implementa el flujo manual de copy-mode primero; este plugin queda anotado
como mejora futura, a evaluar si el flujo manual resulta muy fricative en
el uso diario.

## Bridge nvim → agente

Se reemplaza el módulo propio `lua/user/claude-bridge.lua` (y su test
`claude_bridge_spec.lua`) por el plugin de terceros **`ctbaum/herdr-agents.nvim`**.
Spec de instalación (lazy.nvim), verbatim del README:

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

No instala keymaps por su cuenta. Expone `:ClaudeCode*`/`:Codex*` (de las
plugins upstream) más `:ClaudeHerdrSendSelection`, `:ClaudeHerdrSendDiagnostics`,
`:CodexHerdrSendDiagnostics`, `:CodexSend`, y la API Lua
`require("herdr-agents").send(agent, text)` / `.open(agent)` / `.focus(agent)`.

**Decisión de diseño:** no se usa `:ClaudeHerdrSendSelection` para el
keymap de selección — no está documentado si manda el texto completo
seleccionado o una referencia compacta, y el diseño original (elegido
explícitamente en la migración de tmux: *"Referencia @archivo:líneas"*)
quiere específicamente lo segundo, para no gastar tokens pegando código
que el agente puede leer solo. En cambio, se conserva el módulo propio
(renombrado `lua/user/herdr-bridge.lua`) con el mismo `format_reference()`,
`relative_path()`, `send_selection()`, `send_current_line()`, `send_file()`
de antes — solo se reemplaza el transporte interno: donde antes
`send_to_claude()` hacía `find_claude_pane()` + `tmux send-keys`, ahora
hace `require("herdr-agents").send("claude", text)`. Los keymaps en
`keymaps.lua` quedan textualmente iguales a los de antes, apuntando al
módulo renombrado.

## Navegación nvim ↔ panes

Se reemplaza `smart-splits.nvim` (+ los bindings `Ctrl+hjkl` de
`tmux.conf`) por **`herdr-splits.nvim`**, que requiere instalación en
ambos lados:

- **nvim** (lazy.nvim): navegación `Ctrl+h/j/k/l`, resize `Alt+h/j/k/l`.
- **herdr** (`config.toml`): mismos bindings vía `[[keys.command]]` con
  `type = "plugin_action"`, apuntando a `herdr-splits.nav-*` /
  `herdr-splits.resize-*`.

Nota: los defaults nativos de herdr para foco de panel
(`focus_pane_left/right/up/down`) usan `prefix+h/j/k/l`, no `Ctrl+hjkl`
directo — `herdr-splits.nvim` es lo que da el atajo directo sin prefix,
igual que antes.

## Panel de diff + estado de CI

**`herdr-reviewr`** — sidebar con 3 tabs: *Changes* (diff de archivos
modificados), *All files*, y *PR* (estado del PR/MR con CI checks
pass/fail, comentarios; integra GitHub/GitLab/Azure DevOps vía
`gh`/`glab`/`az` autenticado). Se auto-abre en workspaces de worktrees
nuevos — queda visible sin acción manual, que era el requisito
("verlo todo el tiempo"). Permite además comentar líneas del diff del
agente y mandarle el feedback de vuelta (`v` seleccionar, `c` comentar,
`s` enviar).

`herdr-file-viewer` (árbol + diff con mejor rendering, on-demand) queda
descartado por ahora por redundante con las tabs Changes/All files de
reviewr — se puede sumar después si se extraña el rendering.

## Rama, worktree y estado de git siempre visibles

No requiere plugin — es config nativa de herdr:

```toml
[ui.sidebar.spaces]
rows = [
  ["state_icon", "workspace"],
  ["branch", "git_status"],
]
```

Rolled up por workspace en el sidebar global, junto con el panel de
agentes (`[ui.sidebar.agents]`) que muestra `state_icon`/`workspace`/`tab`/
`agent` por cada agente corriendo, en cualquier workspace.

## Configuración de herdr (`~/.config/herdr/config.toml`)

- Prefix: `ctrl+b` (default de herdr, igual que tmux — sin cambios).
- Tema: `[theme] name = "catppuccin"` (nativo, consistente con nvim y
  WezTerm).
- Notificaciones: `[ui.toast] delivery = "system"` (avisa aunque el
  terminal no tenga foco — más útil ahora que puede haber varios
  workspaces con agentes trabajando en paralelo). Sonido apagado por
  default.
- Plugins instalados: `herdr-plus`, `herdr-reviewr`, `herdr-splits.nvim`
  (lado herdr), `herdr-claude-session-title`.
- Integraciones de agente: `claude`, `codex`, `pi`.

## Organización del repo de dotfiles (cambios)

```
~/Projects/dotfiles/
├── herdr/config.toml            → symlink ~/.config/herdr/config.toml   [nuevo]
├── herdr-plus/projects/*.toml   → symlink ~/.config/herdr-plus/projects/ [nuevo]
├── herdr-plus/worktrees/*.toml  → symlink ~/.config/herdr-plus/worktrees/ [nuevo]
├── bin/herdr-worktree-launch     → symlink ~/.local/bin/...              [nuevo, wrapper branch/worktree]
├── bin/herdr-open-ref            → symlink ~/.local/bin/...              [nuevo, paso 4 del bridge de archivo]
├── nvim/lua/user/plugins/herdr-agents.lua  [nuevo]
├── nvim/lua/user/plugins/herdr-splits.lua  [nuevo, reemplaza smart-splits.lua]
├── nvim/lua/user/herdr-bridge.lua          [nuevo, reemplaza claude-bridge.lua]
├── nvim/tests/herdr_bridge_spec.lua        [nuevo, reemplaza claude_bridge_spec.lua]
├── tmux/                         [eliminado]
├── bin/tmux-project*             [eliminado]
├── bin/lib/tmux-project-lib.sh   [eliminado]
├── nvim/lua/user/claude-bridge.lua [eliminado]
├── nvim/tests/claude_bridge_spec.lua [eliminado]
└── tests/tmux-*.bats             [eliminado]
```

`install.sh` pierde el bootstrap de TPM/tmux y suma la instalación de los
plugins de herdr/herdr-plus listados arriba (idempotente, igual que el
patrón ya usado para TPM).

## Verificación

1. herdr, herdr-plus, herdr-reviewr, herdr-splits.nvim y
   herdr-claude-session-title instalados y visibles en `herdr plugin list`.
2. Integraciones `claude`/`codex`/`pi` instaladas
   (`herdr integration install <agente>`), Codex y Pi CLI presentes.
3. Lanzar `aical` sin worktree: workspace nuevo, tab `claude` con Claude
   corriendo, sidebar global muestra su estado.
4. Lanzar `aical` con worktree + rama nueva y con rama existente: confirmar
   que `herdr worktree create --branch` resuelve ambos casos sin lógica
   adicional, y que Worktree Auto-Layout aplica el layout del TOML
   correspondiente.
5. Abrir un segundo agente (Codex) en el mismo workspace: aparece como tab
   propio, `prefix+1`/`prefix+2` saltan entre ambos.
6. `/rename` (o equivalente) en un agente: el tab correspondiente se
   renombra solo, vía herdr-claude-session-title.
7. Copy-mode: seleccionar una referencia `archivo:línea` del output del
   agente, copiarla, y confirmar que el keybinding propio abre el archivo
   en nvim en la línea correcta.
8. `herdr-agents.nvim`: mandar selección de nvim al agente, confirmar que
   llega al prompt sin enviarse sola.
9. `herdr-splits.nvim`: cruzar de nvim a panes de herdr y viceversa con
   `Ctrl+hjkl`, resize con `Alt+hjkl`.
10. `herdr-reviewr` se auto-abre en un workspace de worktree nuevo, muestra
    diff de archivos modificados y estado de CI del PR asociado (si existe).
11. Sidebar `[ui.sidebar.spaces]` muestra rama y git status por workspace
    sin entrar a ninguno.

## Fuera de alcance (por ahora)

- Plugin propio de apertura "automágica" de archivos referenciados por el
  agente (picker fuzzy sobre scrollback escaneado) — ver sección
  correspondiente arriba.
- Panel nvim/terminal como split fijo simultáneo dentro del tab de
  agente (vs. zoomed on-demand) — decisión pausada, se resuelve con el uso.
- `herdr-file-viewer` — descartado por redundante con `herdr-reviewr`,
  puede reconsiderarse después.
- Integración con otros agentes más allá de Claude Code, Codex y Pi.
