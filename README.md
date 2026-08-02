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
  default layout. `prefix+a` — `herdr-plus` quick actions.
- `herdr worktree create --cwd <repo> --branch <rama>` — new or existing
  branch in an isolated worktree; Worktree Auto-Layout applies the project
  layout automatically once it's ready. Bound to `prefix+y` (new worktree);
  `prefix+u` opens an existing worktree, `prefix+i` removes one (destructive
  — no confirmation).
- `herdr-worktree-launch [<repo>]` — interactive fzf picker for
  branch + worktree yes/no, for when you need more control than the
  default Project layout gives you.
- `prefix+shift+y` — new workspace. `prefix+shift+u` toggles back to the
  last-focused workspace (`herdr-last-workspace`).
- `prefix+n` — new tab. `prefix+shift+n` — rename tab. `prefix+m`/`prefix+,`
  — previous/next tab. `prefix+1`..`prefix+9` — jump straight to a tab
  (one per agent running in the current workspace).
- `Ctrl+h/j/k/l` — move between panes, seamlessly across herdr and neovim
  splits. `Alt+h/j/k/l` resizes.
- `prefix+[` — copy mode (search `/`, select `v`/Space, copy `y`/Enter).
  `prefix+o` opens whatever `archivo:línea` you just copied, in nvim.
- `prefix+r` — toggle the diff + CI panel (`herdr-reviewr`).
- `prefix+f` — open whatever files are visible on screen in a fuzzy picker
  (`termscope`), no manual copy needed. `prefix+shift+f` does the same for
  visible links/URLs.
- `prefix+shift+e` — git-aware file/diff/markdown viewer, split pane
  (`herdr-file-viewer`); `prefix+d` opens it in a full tab.
- `prefix+t` — unified fuzzy navigator across workspaces, agents, sessions,
  projects and directories (`herdr-navigator`); `prefix+shift+t` opens it as
  a side pane; `prefix+shift+g` jumps back to the previous location.
- `prefix+p` — command palette: fuzzy-run any action from any installed
  plugin.
- `prefix+c` — open the current branch's GitHub PR in the browser
  (`gh-pr`); the same plugin also adds a `$pr` status token to the sidebar
  (branch row) that refreshes automatically on focus/worktree events.
- `Ctrl+shift+u` opens the agent usage/rate-limit panel, `Ctrl+shift+m`
  refreshes the sidebar meters (`herdr-agent-usage`); adds `$provider`,
  `$limit` and `$context` rows to the agents sidebar. Needs a Go toolchain
  to build (`make build` in the plugin dir) if the prebuilt binary download
  fails.
- Tabs auto-rename to match their foreground process (e.g. `nvim`,
  `claude`) and get a `[N]` jump-number prefix, automatically
  (`herdr-automatic-rename`); disables the "name this tab" prompt on new
  tabs (`prompt_new_tab_name = false`).
- In neovim: `<leader>cs` (visual) sends the selection as `@file#Lx-y` to
  the agent's tab; `<leader>cl` sends the current line; `<leader>cf` sends
  a whole-file reference. None of them press Enter for you.
- Renaming a Claude session (`/rename` mid-session) renames its herdr tab
  to match, automatically (`herdr-claude-session-title`).
- Markdown files (agent-written plans, docs) render automatically in
  neovim — headers, checkboxes, code fences, tables (`render-markdown.nvim`).
  Mermaid blocks inside them don't render as diagrams there; `<leader>mp`
  opens a live-reloading browser preview that does (`markdown-preview.nvim`).
- `<leader>xx` opens a Trouble panel with all workspace diagnostics;
  `<leader>xX` limits it to the current buffer — useful for triaging LSP
  errors after a large multi-file agent edit (`trouble.nvim`).

## Tests

```bash
bats tests/*.bats
(cd nvim && nvim --headless -u NONE -c "set rtp+=." -c "luafile tests/herdr_bridge_spec.lua")
```
