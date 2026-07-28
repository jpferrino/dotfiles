# dotfiles

tmux + neovim + WezTerm + Claude Code, wired for a keyboard-only,
per-project workflow.

## Setup (fresh machine)

```bash
./install.sh                          # symlinks + bootstraps TPM and tmux plugins
./packages/install-packages.sh        # needs sudo, run interactively
./packages/install-tree-sitter-cli.sh # needed before neovim compiles parsers
./packages/install-neovim.sh
./packages/install-font.sh
```

Then open a new WezTerm window (or run `tmux-project` from any terminal).

`nvim/lazy-lock.json` is committed so plugin versions are reproducible. After
a fresh clone, run `:Lazy restore` in neovim to sync the installed plugins back
to the locked revisions.

## Usage

- `tmux-project` — pick a folder under `~/Projects` (or `$HOME`), name the
  session, optionally pick/create a branch and a worktree.
- `tmux-project <folder>` — skip the folder picker.
- `Super+P` in WezTerm — open a new window straight into `tmux-project`.
- `prefix+s` / `prefix+F` — switch between project sessions.
- `Ctrl+h/j/k/l` — move between panes, seamlessly across tmux and neovim
  splits.
- In neovim: `<leader>cs` (visual) sends the selection as `@file#Lx-y` to
  the Claude pane; `<leader>cl` sends the current line; `<leader>cf` sends
  a whole-file reference. None of them press Enter for you.
- Renaming the Claude session (`-n` at start, or `/rename` mid-session)
  renames the tmux session to match, automatically.

## Tests

```bash
bats tests/*.bats
(cd nvim && nvim --headless -u NONE -c "set rtp+=." -c "luafile tests/claude_bridge_spec.lua")
```
