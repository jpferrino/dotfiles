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
- `prefix+shift+y` — new workspace.
- `prefix+n` — new tab. `prefix+shift+n` — rename tab. `prefix+m`/`prefix+,`
  — previous/next tab. `prefix+1`..`prefix+9` — jump straight to a tab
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
