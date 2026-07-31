# tmux + neovim + Claude Workflow Implementation Plan

> **Deprecado:** reemplazado por [2026-07-30-tmux-to-herdr-migration.md](2026-07-30-tmux-to-herdr-migration.md) — este plan implementa la arquitectura de tmux, ya retirada; ver también [2026-07-30-herdr-migration-design.md](../specs/2026-07-30-herdr-migration-design.md).

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a keyboard-only tmux+neovim+WezTerm environment where one script (`tmux-project`) opens a per-project tmux session (Claude left, nvim top-right, terminal bottom-right), with native Claude Code worktree support, automatic session-name sync, and a keymap to send file/line references from nvim to the Claude pane.

**Architecture:** Everything lives in a new git repo, `~/Projects/dotfiles`, symlinked into place (`~/.tmux.conf`, `~/.config/nvim`, `~/.config/wezterm`, `~/.local/bin/tmux-project`). The launcher script's decision logic (which branch/worktree mode maps to which working directory and `claude` flags) is factored into pure, unit-tested shell functions, separate from the interactive `fzf`/`read` prompts that wire them together. Neovim uses `lazy.nvim` with one file per plugin under `lua/user/plugins/`. A small custom Lua module (not a third-party plugin) bridges nvim and the Claude tmux pane via `tmux send-keys`, locating that pane through a `@role=claude` pane user-option set by the launcher script.

**Tech Stack:** bash, tmux 3.4, neovim (upgraded to >=0.10 via prebuilt binary), Lua (lazy.nvim plugin specs), bats-core (shell tests), WezTerm (Flatpak).

## Global Constraints

- Target machine: Pop!_OS 24.04 (apt), COSMIC desktop, Wayland. `sudo` requires an interactive password — any `apt-get install` step must be run by the user, not assumed to succeed unattended.
- tmux 3.4 is already installed system-wide; do not require a newer tmux.
- neovim from apt is 0.9.5 and must NOT be used — install a >=0.10 build from GitHub releases into `~/.local/bin`, never touching the apt package.
- `fd-find` installs its binary as `fdfind` on Debian/Ubuntu; a `fd` symlink into `~/.local/bin` is required.
- WezTerm has no native apt package on Pop!_OS; install via Flatpak (`flathub org.wezfurlong.wezterm`, already configured as a remote on this machine).
- tmux prefix stays the default `Ctrl+b` — do not remap it.
- Claude Code CLI is already installed (`~/.local/bin/claude`, v2.1.220) and supports `-w`/`--worktree <name>` (creates `.claude/worktrees/<name>/` on a new branch `worktree-<name>`, at the repository root — this path is fixed by Claude Code, not configurable) and `-n`/`--name <name>` (sets the session's display name and terminal title, updated live by `/rename` too).
- The picker for "no repo specified" only lists the first level of `~/Projects/*` plus `$HOME` — not recursive.
- Repo git identity for `~/Projects/dotfiles` is already configured locally: `user.name = "Juan Pablo Ferriño"`, `user.email = "jpferrino@gmail.com"`.
- Every interactive external program (`claude`, `nvim`, `fzf`) that a test would otherwise have to run for real gets stubbed with a lightweight shell shim on `PATH` for that test only — this isolates *our* script/config logic from third-party programs that need auth, a TTY, or a trust prompt to run. It is not mocking business logic; it exists nowhere near the pure functions, which get real unit tests with no stand-ins.

---

### Task 1: Repo scaffolding and symlink installer

**Files:**
- Create: `~/Projects/dotfiles/install.sh`
- Create: `~/Projects/dotfiles/.gitignore`

**Interfaces:**
- Produces: `install.sh` — idempotent script, no arguments, symlinks `tmux/tmux.conf` → `~/.tmux.conf`, `nvim/` → `~/.config/nvim`, `wezterm/` → `~/.config/wezterm`, `bin/tmux-project` → `~/.local/bin/tmux-project`. Backs up any pre-existing non-symlink file/dir at the destination before linking.

- [ ] **Step 1: Create the directory skeleton**

```bash
mkdir -p ~/Projects/dotfiles/{tmux,nvim/lua/user/plugins,nvim/tests,wezterm,bin/lib,tests,docs/superpowers/plans}
```

- [ ] **Step 2: Write `.gitignore`**

```gitignore
*.backup-*
.DS_Store
```

- [ ] **Step 3: Write `install.sh`**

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

link "$DOTFILES_DIR/tmux/tmux.conf" "$HOME/.tmux.conf"
link "$DOTFILES_DIR/nvim" "$HOME/.config/nvim"
link "$DOTFILES_DIR/wezterm" "$HOME/.config/wezterm"
link "$DOTFILES_DIR/bin/tmux-project" "$HOME/.local/bin/tmux-project"

echo "Listo. Si todavía no corriste packages/install-packages.sh, hacelo ahora."
```

```bash
chmod +x ~/Projects/dotfiles/install.sh
```

- [ ] **Step 4: Run it and verify the symlinks**

Run: `~/Projects/dotfiles/install.sh`
Expected output: four `Linked ... -> ...` lines, no `Backed up` lines (nothing exists at those paths yet on this machine).

Run: `readlink -f ~/.tmux.conf ~/.config/nvim ~/.config/wezterm ~/.local/bin/tmux-project`
Expected: each resolves under `/home/juanpablo/Projects/dotfiles/...`.

- [ ] **Step 5: Run it again to confirm idempotency**

Run: `~/Projects/dotfiles/install.sh`
Expected: same four `Linked` lines, still no `Backed up` lines (re-linking a symlink to the same target is a no-op for `ln -sfn`).

- [ ] **Step 6: Commit**

```bash
cd ~/Projects/dotfiles
git add install.sh .gitignore
git commit -m "Add dotfiles repo scaffolding and symlink installer"
```

---

### Task 2: System packages, Nerd Font, neovim upgrade, WezTerm install

**Files:**
- Create: `~/Projects/dotfiles/packages/install-packages.sh`
- Create: `~/Projects/dotfiles/packages/install-neovim.sh`
- Create: `~/Projects/dotfiles/packages/install-font.sh`

**Interfaces:**
- Produces: after running these three scripts, `rg`, `fd`, `fzf`, `bats`, `wl-copy`/`wl-paste`, `nvim` (>=0.10, from `~/.local/bin`), the JetBrainsMono Nerd Font, and the WezTerm flatpak are all available.

> This task needs `sudo` (password required on this machine) and network access. Run it yourself; don't expect it to run unattended.

- [ ] **Step 1: Write `packages/install-packages.sh`**

```bash
#!/usr/bin/env bash
set -euo pipefail

sudo apt-get update
sudo apt-get install -y ripgrep fd-find fzf wl-clipboard bats

mkdir -p "$HOME/.local/bin"
if ! command -v fd >/dev/null 2>&1; then
  ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"
fi

flatpak install -y flathub org.wezfurlong.wezterm

echo "OK: rg=$(command -v rg), fd=$(command -v fd), fzf=$(command -v fzf), bats=$(command -v bats), wl-copy=$(command -v wl-copy)"
```

```bash
chmod +x ~/Projects/dotfiles/packages/install-packages.sh
```

- [ ] **Step 2: Run it and verify**

Run: `~/Projects/dotfiles/packages/install-packages.sh`
Expected: the final `OK: ...` line prints a real path for each tool (no empty values).

Run: `flatpak list | grep -i wezterm`
Expected: one line for `org.wezfurlong.wezterm`.

- [ ] **Step 3: Write `packages/install-neovim.sh`**

**Correction (found by the final whole-branch review):** the original
script installed the neovim *distribution* (the prebuilt binary tarball)
into `$HOME/.local/share/nvim` — which is exactly `vim.fn.stdpath("data")`,
the SAME directory neovim itself uses to store `lazy/` (every plugin),
`mason/` (every installed language server), and `lazy-lock.json`. The
script's own `rm -rf "$HOME/.local/share/nvim"` line, meant to clear out a
stale distribution before extracting a fresh one, was silently also
wiping every installed plugin and language server on every re-run — the
one thing you'd actually run this script for (upgrading neovim) would
have destroyed the rest of the setup. The distribution now installs to
its own directory, `~/.local/opt/nvim`, well away from `stdpath("data")`.

```bash
#!/usr/bin/env bash
set -euo pipefail

LATEST_JSON="$(curl -fsSL https://api.github.com/repos/neovim/neovim/releases/latest)"
ASSET_URL="$(printf '%s' "$LATEST_JSON" \
  | grep -o '"browser_download_url": *"[^"]*nvim-linux-x86_64\.tar\.gz"' \
  | sed -E 's/.*"(https[^"]+)"/\1/')"

if [ -z "$ASSET_URL" ]; then
  echo "No encontré el asset nvim-linux-x86_64.tar.gz en el último release." >&2
  echo "Revisá manualmente: https://github.com/neovim/neovim/releases/latest" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

curl -fsSL -o "$TMP_DIR/nvim.tar.gz" "$ASSET_URL"

NVIM_DIST="$HOME/.local/opt/nvim"
rm -rf "$NVIM_DIST"
mkdir -p "$NVIM_DIST"
tar -xzf "$TMP_DIR/nvim.tar.gz" -C "$NVIM_DIST" --strip-components=1

mkdir -p "$HOME/.local/bin"
ln -sf "$NVIM_DIST/bin/nvim" "$HOME/.local/bin/nvim"

echo "Instalado: $("$HOME/.local/bin/nvim" --version | head -1)"
```

```bash
chmod +x ~/Projects/dotfiles/packages/install-neovim.sh
```

- [ ] **Step 4: Run it and verify the version**

Run: `~/Projects/dotfiles/packages/install-neovim.sh`
Expected: prints `Instalado: NVIM v0.1x.y` with a version >= 0.10.

Run: `hash -r && which nvim && nvim --version | head -1`
Expected: `which nvim` resolves to `/home/juanpablo/.local/bin/nvim` (confirms `~/.local/bin` is ahead of `/usr/bin` on `PATH`, same as it already is for `claude` and `gh`), and the version is >= 0.10.

- [ ] **Step 5: Write `packages/install-font.sh`**

```bash
#!/usr/bin/env bash
set -euo pipefail

FONT_DIR="$HOME/.local/share/fonts/JetBrainsMonoNerdFont"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "$FONT_DIR"
curl -fsSL -o "$TMP_DIR/JetBrainsMono.zip" \
  "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip"
unzip -oq "$TMP_DIR/JetBrainsMono.zip" -d "$FONT_DIR"
fc-cache -f "$FONT_DIR" >/dev/null

echo "Fuentes instaladas en $FONT_DIR"
```

```bash
chmod +x ~/Projects/dotfiles/packages/install-font.sh
```

- [ ] **Step 6: Run it and verify**

Run: `~/Projects/dotfiles/packages/install-font.sh`

Run: `fc-list | grep -i "JetBrainsMono Nerd Font" | head -3`
Expected: at least one matching font file listed.

- [ ] **Step 7: Commit**

```bash
cd ~/Projects/dotfiles
git add packages/
git commit -m "Add package/font/neovim installation scripts"
```

---

### Task 3: tmux.conf — core settings

**Files:**
- Create: `~/Projects/dotfiles/tmux/tmux.conf`

**Interfaces:**
- Produces: `~/.tmux.conf` (via the Task 1 symlink) with `base-index 1` / `pane-base-index 1` — every later task that addresses panes as `session:1.1` depends on this.

- [ ] **Step 1: Write the core settings block**

```tmux
# ~/.tmux.conf (symlinked from ~/Projects/dotfiles/tmux/tmux.conf)

# --- Core behavior ---
set -g escape-time 10
set -g base-index 1
setw -g pane-base-index 1
set -g renumber-windows on
set -g mouse on
set -g focus-events on
set -g history-limit 10000

# --- True color ---
set -g default-terminal "tmux-256color"
set -ga terminal-overrides ",xterm-256color:Tc,wezterm:Tc"

# --- Copy mode ---
setw -g mode-keys vi
```

- [ ] **Step 2: Verify the settings load cleanly**

Run: `tmux -f ~/Projects/dotfiles/tmux/tmux.conf new-session -d -s tp-verify-core`
Run: `tmux show-options -g escape-time; tmux show-options -g base-index; tmux show-options -g mouse`
Expected: `escape-time 10`, `base-index 1`, `mouse on`.
Run: `tmux kill-session -t tp-verify-core`

- [ ] **Step 3: Commit**

```bash
cd ~/Projects/dotfiles
git add tmux/tmux.conf
git commit -m "Add tmux core settings"
```

---

### Task 4: tmux.conf — TPM and plugin list

**Files:**
- Modify: `~/Projects/dotfiles/tmux/tmux.conf` (append plugin block at the end)

**Interfaces:**
- Consumes: nothing new.
- Produces: `~/.tmux/plugins/tpm` cloned; plugins installed under `~/.tmux/plugins/`.

- [ ] **Step 1: Bootstrap TPM from `install.sh`**

**Correction (found by the final whole-branch review):** this step originally
cloned TPM with a one-off manual `git clone`, and nothing carried that
forward into `install.sh` or the README. On a genuinely fresh machine the
`run '~/.tmux/plugins/tpm/tpm'` line at the end of `tmux.conf` then silently
no-ops: no catppuccin theme, no tmux-fzf, no resurrect/continuum. The clone
now lives in `install.sh`, guarded so it stays idempotent.

Append to `~/Projects/dotfiles/install.sh`, after the existing `link` calls:

```bash
# --- TPM (tmux plugin manager) bootstrap ---
# tmux.conf ends with `run '~/.tmux/plugins/tpm/tpm'`, which silently no-ops if
# TPM isn't cloned: no catppuccin, no tmux-fzf, no resurrect/continuum.
if [ ! -d "$HOME/.tmux/plugins/tpm" ]; then
  git clone https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"
fi
"$HOME/.tmux/plugins/tpm/bin/install_plugins"
```

Run: `~/Projects/dotfiles/install.sh` twice.
Expected: exits 0 both times; the second run prints `Already installed "tpm"`
(and one such line per plugin) rather than re-cloning or erroring.

- [ ] **Step 2: Append the plugin block to `tmux/tmux.conf`**

```tmux

# --- Plugin manager (TPM) ---
set -g @plugin 'tmux-plugins/tpm'
set -g @plugin 'tmux-plugins/tmux-sensible'
set -g @plugin 'tmux-plugins/tmux-resurrect'
set -g @plugin 'tmux-plugins/tmux-continuum'
set -g @plugin 'tmux-plugins/tmux-yank'
set -g @plugin 'sainnhe/tmux-fzf'
set -g @plugin 'catppuccin/tmux'

# Auto-restore is deliberately OFF. tmux-resurrect does not persist pane user
# options, so a restored session loses the `@role=claude` pane tag, and `claude`
# is not in its restorable-process whitelist either — the pane comes back empty.
# Both tmux-project-sync-claude-name and the neovim claude-bridge then fail
# silently. The tmux-project launcher recreates sessions on demand (tagging
# @role correctly), so restore-after-reboot is not load-bearing here.
# Manual prefix+Ctrl-s / prefix+Ctrl-r still work if you want them.
set -g @continuum-restore 'off'
set -g @catppuccin_flavor 'mocha'
set -g @catppuccin_window_status_style 'rounded'

run '~/.tmux/plugins/tpm/tpm'
```

**Correction (found by the final whole-branch review):** two changes here.
(1) `@continuum-restore` was `'on'`, which silently broke the `@role=claude`
pane tag on every auto-restore — see the comment above. (2) The
`@catppuccin_status_modules_right 'session'` line was dropped: it is a
catppuccin **v1** option and has no effect on the v2 series that actually
ships today. The session name is instead composed explicitly into
`status-left` in Task 5, Step 5.

- [ ] **Step 3: Install the plugins headlessly and verify**

Run: `~/.tmux/plugins/tpm/bin/install_plugins`
Expected: no errors; `ls ~/.tmux/plugins` lists `tpm`, `tmux-sensible`, `tmux-resurrect`, `tmux-continuum`, `tmux-yank`, `tmux-fzf`, `tmux`  (the catppuccin plugin directory is named `tmux`, published from `catppuccin/tmux`).

Run: `tmux -f ~/Projects/dotfiles/tmux/tmux.conf new-session -d -s tp-verify-plugins`
Run: `tmux capture-pane -pt tp-verify-plugins`
Expected: a status bar line renders without a raw `#{...}` format error visible in the output.
Run: `tmux kill-session -t tp-verify-plugins`

- [ ] **Step 4: Commit**

```bash
cd ~/Projects/dotfiles
git add tmux/tmux.conf
git commit -m "Add TPM and tmux plugin list"
```

---

### Task 5: tmux.conf — pane navigation bridge and session-rename sync

**Correction (found during execution):** the original design called this a
`pane-title-changed` hook. That hook does not exist in tmux — verified
against `man tmux` on this machine (tmux 3.4) and against upstream tmux's
CHANGES file; tmux has no hook that fires when a pane's title changes. The
real mechanism below reuses `status-interval` (the same technique
`tmux-continuum`, already one of our plugins, uses for its periodic
autosave): a tiny script runs on every status-bar refresh and renames the
session if the Claude pane's title has changed since last check. This is
polling, not push, but at `status-interval 2` the lag is imperceptible.

**Files:**
- Create: `~/Projects/dotfiles/bin/tmux-project-sync-claude-name`
- Test: `~/Projects/dotfiles/tests/tmux-project-sync-claude-name.bats`
- Modify: `~/Projects/dotfiles/tmux/tmux.conf` (append navigation block +
  `status-interval` + the sync call in `status-right`)
- Modify: `~/Projects/dotfiles/install.sh` (add one more `link` call, same
  pattern as the existing `bin/tmux-project` line, so a fresh machine picks
  up this script too)

**Interfaces:**
- Consumes: the `@role` pane user option, which Task 7 sets on the Claude pane.
- Produces: `Ctrl+h/j/k/l` pane navigation that cooperates with `smart-splits.nvim` (Task 12); `bin/tmux-project-sync-claude-name <session>` — idempotent, renames the session to match the `@role=claude` pane's current title if they differ, no-ops otherwise.

- [ ] **Step 1: Write the failing test**

```bash
#!/usr/bin/env bats

setup() {
  SESSION="$(basename "$(mktemp -u /tmp/tpsyncXXXXXX)")"
  tmux new-session -d -s "$SESSION"
}

teardown() {
  tmux kill-session -t "$SESSION" 2>/dev/null || true
}

@test "renames the session to match the @role=claude pane's title" {
  tmux set-option -p -t "${SESSION}:1.1" @role claude
  tmux select-pane -t "${SESSION}:1.1" -T "renamed-by-sync"

  run "$BATS_TEST_DIRNAME/../bin/tmux-project-sync-claude-name" "$SESSION"
  [ "$status" -eq 0 ]

  run tmux display-message -p -t renamed-by-sync '#{session_name}'
  [ "$output" = "renamed-by-sync" ]
  SESSION="renamed-by-sync"
}

@test "no-ops when the title already matches the session name" {
  tmux set-option -p -t "${SESSION}:1.1" @role claude
  tmux select-pane -t "${SESSION}:1.1" -T "$SESSION"

  run "$BATS_TEST_DIRNAME/../bin/tmux-project-sync-claude-name" "$SESSION"
  [ "$status" -eq 0 ]

  run tmux display-message -p -t "$SESSION" '#{session_name}'
  [ "$output" = "$SESSION" ]
}

@test "no-ops on the second run when the title contains a dot" {
  # tmux normalizes '.' and ':' to '_' in session names, so a raw title never
  # equals the session name it produced. Without normalizing before comparing,
  # the script re-renames on every status-interval tick.
  tmux set-option -p -t "${SESSION}:1.1" @role claude
  tmux select-pane -t "${SESSION}:1.1" -T "aical v2.0"

  run "$BATS_TEST_DIRNAME/../bin/tmux-project-sync-claude-name" "$SESSION"
  [ "$status" -eq 0 ]

  SESSION="aical v2_0"
  run tmux display-message -p -t "$SESSION" '#{session_name}'
  [ "$output" = "aical v2_0" ]

  # Second run must exit early without calling rename-session. Assert with
  # [[ ]] rather than `! grep`: a `!`-negated command is exempt from set -e,
  # so it would never fail the test.
  run bash -x "$BATS_TEST_DIRNAME/../bin/tmux-project-sync-claude-name" "$SESSION"
  [ "$status" -eq 0 ]
  [[ "$output" != *"rename-session"* ]]
}

@test "no-ops when no pane has @role=claude" {
  run "$BATS_TEST_DIRNAME/../bin/tmux-project-sync-claude-name" "$SESSION"
  [ "$status" -eq 0 ]

  run tmux display-message -p -t "$SESSION" '#{session_name}'
  [ "$output" = "$SESSION" ]
}
```

- [ ] **Step 2: Run the test and confirm it fails**

Run: `bats ~/Projects/dotfiles/tests/tmux-project-sync-claude-name.bats`
Expected: FAIL — `bin/tmux-project-sync-claude-name` does not exist yet.

- [ ] **Step 3: Write `bin/tmux-project-sync-claude-name`**

```bash
#!/usr/bin/env bash
# Called periodically from tmux's status-right (via status-interval), since
# tmux has no hook that fires on a pane's title changing. Renames the
# session to match the @role=claude pane's current title when they differ.
set -euo pipefail

session="${1:-}"
[ -n "$session" ] || exit 0

claude_pane="$(tmux list-panes -t "$session" -F '#{pane_id} #{@role}' 2>/dev/null \
  | awk '$2 == "claude" { print $1; exit }')"
[ -n "$claude_pane" ] || exit 0

title="$(tmux display-message -p -t "$claude_pane" '#{pane_title}' 2>/dev/null || true)"
[ -n "$title" ] || exit 0

# tmux silently rewrites '.' and ':' to '_' in session names (they are its
# target separators), so a raw title like "aical v2.0" becomes the session
# "aical v2_0". Compare against the normalized form, otherwise the equality
# check can never hold and we'd re-issue rename-session every status-interval
# tick, forever. The rename itself still passes the raw title — tmux applies
# its own normalization there.
normalized="${title//[.:]/_}"
[ "$normalized" = "$session" ] && exit 0

tmux rename-session -t "$session" "$title"
```

**Correction (found by the final whole-branch review):** the comparison was
originally `[ "$title" = "$session" ]`, against the RAW pane title. Because
tmux normalizes `.` and `:` to `_` when it applies `rename-session`, any
title containing one of those characters could never equal the resulting
session name — so this script, which runs every 2 s from `status-interval`,
re-issued `rename-session` on every single tick, forever.

```bash
chmod +x ~/Projects/dotfiles/bin/tmux-project-sync-claude-name
```

- [ ] **Step 4: Run the test and confirm it passes**

Run: `bats ~/Projects/dotfiles/tests/tmux-project-sync-claude-name.bats`
Expected: `4 tests, 0 failures`.

- [ ] **Step 5: Append the navigation block and wire the sync script into `tmux/tmux.conf`**

```tmux

# --- Seamless pane navigation with neovim (smart-splits.nvim) ---
is_vim="ps -o state= -o comm= -t '#{pane_tty}' | grep -iqE '^[^TXZ ]+ +(\\S+\\/)?g?(view|n?vim?x?)(diff)?$'"

bind-key -n C-h if-shell "$is_vim" "send-keys C-h" "select-pane -L"
bind-key -n C-j if-shell "$is_vim" "send-keys C-j" "select-pane -D"
bind-key -n C-k if-shell "$is_vim" "send-keys C-k" "select-pane -U"
bind-key -n C-l if-shell "$is_vim" "send-keys C-l" "select-pane -R"

bind-key -T copy-mode-vi C-h select-pane -L
bind-key -T copy-mode-vi C-j select-pane -D
bind-key -T copy-mode-vi C-k select-pane -U
bind-key -T copy-mode-vi C-l select-pane -R

# --- Sync tmux session name with the Claude pane's title ---
# tmux has no hook for "pane title changed", so this piggybacks on the
# periodic status-bar refresh instead (same technique tmux-continuum uses
# for its autosave).
set -g status-interval 2
set -g status-right '#(~/.local/bin/tmux-project-sync-claude-name "#{session_name}")#[default]'

# The session name is the whole point of the rename-sync feature, so give it a
# real slot. catppuccin v2 does not set status-left itself, and tmux's default
# status-left-length is 10 — which chopped "muy-larga-sesion" down to "[muy-larg".
# Falls back to a plain "#S" if catppuccin isn't loaded, so the name is never
# blank (the module expands to nothing when the plugin is missing).
set -g status-left-length 60
set -g status-left "#{?#{==:#{E:@catppuccin_status_session},},#[bold] #S ,#{E:@catppuccin_status_session}}"
```

Note: `status-right` runs the command in a subshell for its side effect
(the rename) and displays whatever it prints to stdout — our script prints
nothing on success, so this is invisible in the status bar itself.

**Correction (found by the final whole-branch review):** the `status-left`
block above was missing entirely. Because our `status-right` fully overrides
catppuccin's right-hand slot with a command that prints nothing, and
catppuccin v2 never sets `status-left`, the session name fell back to tmux's
default `status-left` under the default `status-left-length` of **10** — so
`muy-larga-sesion-de-prueba` rendered as `[muy-larg`. Since renaming the
session to match the Claude pane is the headline feature of this task, the
name now gets an explicit 60-column slot.

Run: `tmux -L v6 -f ~/Projects/dotfiles/tmux/tmux.conf new-session -d -s muy-larga-sesion-de-prueba`
Run: `tmux -L v6 display-message -p -t muy-larga-sesion-de-prueba '#{T:status-left}'`
Expected: the expansion contains the FULL `muy-larga-sesion-de-prueba`, not a
10-character prefix. (`tmux -L v6 kill-server` to clean up.)

- [ ] **Step 6: Add the new script to `install.sh` and re-run it**

In `install.sh`, add one more line next to the existing
`link "$DOTFILES_DIR/bin/tmux-project" "$HOME/.local/bin/tmux-project"`:

```bash
link "$DOTFILES_DIR/bin/tmux-project-sync-claude-name" "$HOME/.local/bin/tmux-project-sync-claude-name"
```

```bash
~/Projects/dotfiles/install.sh
readlink -f ~/.local/bin/tmux-project-sync-claude-name
```

Expected: resolves to `~/Projects/dotfiles/bin/tmux-project-sync-claude-name`.

```bash
tmux -f ~/Projects/dotfiles/tmux/tmux.conf new-session -d -s tp-verify-sync
tmux set-option -p -t tp-verify-sync:1.1 @role claude
tmux select-pane -t tp-verify-sync:1.1 -T "renamed-live"
sleep 3
tmux display-message -p -t renamed-live '#{session_name}'
```

Expected: the last command prints `renamed-live` (the 3-second sleep lets
one `status-interval 2` refresh happen).

Run: `tmux kill-session -t renamed-live`

- [ ] **Step 7: Commit**

```bash
cd ~/Projects/dotfiles
git add bin/tmux-project-sync-claude-name tests/tmux-project-sync-claude-name.bats tmux/tmux.conf install.sh
git commit -m "Add tmux pane navigation bridge and session-rename sync"
```

---

### Task 6: `tmux-project` pure helper functions

**Files:**
- Create: `~/Projects/dotfiles/bin/lib/tmux-project-lib.sh`
- Test: `~/Projects/dotfiles/tests/tmux-project-lib.bats`

**Interfaces:**
- Produces:
  - `sanitize_session_name(raw) -> stdout` — strips `.`/`:`, collapses whitespace to `-`.
  - `slugify(raw) -> stdout` — lowercase, non-alnum → `-`, trimmed.
  - `default_session_name(dir, [branch]) -> stdout`.
  - `is_git_repo(dir) -> exit code 0/1`.
  - `native_worktree_path(repo_root, name) -> stdout` — `<repo_root>/.claude/worktrees/<name>`.
- Consumed by: Task 7 and Task 8's `bin/tmux-project`.

- [ ] **Step 1: Write the failing tests**

```bash
#!/usr/bin/env bats

setup() {
  source "$BATS_TEST_DIRNAME/../bin/lib/tmux-project-lib.sh"
}

@test "sanitize_session_name strips dots and colons" {
  result="$(sanitize_session_name "my.repo:name")"
  [ "$result" = "myreponame" ]
}

@test "sanitize_session_name collapses whitespace to dashes" {
  result="$(sanitize_session_name "my repo   name")"
  [ "$result" = "my-repo-name" ]
}

@test "slugify lowercases and dashes non-alnum" {
  result="$(slugify "Feature/Auth Refactor!")"
  [ "$result" = "feature-auth-refactor" ]
}

@test "slugify trims leading and trailing dashes" {
  result="$(slugify "--Weird--")"
  [ "$result" = "weird" ]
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

@test "native_worktree_path builds the .claude/worktrees path" {
  result="$(native_worktree_path "/repo" "feature-x")"
  [ "$result" = "/repo/.claude/worktrees/feature-x" ]
}
```

- [ ] **Step 2: Run the tests and confirm they fail**

Run: `bats ~/Projects/dotfiles/tests/tmux-project-lib.bats`
Expected: FAIL — `bin/lib/tmux-project-lib.sh` does not exist yet, `source` errors out.

- [ ] **Step 3: Write `bin/lib/tmux-project-lib.sh`**

```bash
#!/usr/bin/env bash
# Pure/testable helper functions for tmux-project.
# is_git_repo and native_worktree_path shell out to git/printf only —
# no network, no tmux, no interactive prompts.

sanitize_session_name() {
  local raw="$1"
  printf '%s' "$raw" | tr -s '[:space:]' '-' | tr -d '.:'
}

slugify() {
  local raw="$1"
  printf '%s' "$raw" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'
}

default_session_name() {
  local dir="$1" branch="${2:-}"
  local base
  base="$(basename "$dir")"
  if [ -n "$branch" ]; then
    sanitize_session_name "${base}-${branch}"
  else
    sanitize_session_name "$base"
  fi
}

is_git_repo() {
  git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1
}

native_worktree_path() {
  local repo_root="$1" name="$2"
  printf '%s/.claude/worktrees/%s' "$repo_root" "$name"
}
```

```bash
chmod +x ~/Projects/dotfiles/bin/lib/tmux-project-lib.sh
```

- [ ] **Step 4: Run the tests and confirm they pass**

Run: `bats ~/Projects/dotfiles/tests/tmux-project-lib.bats`
Expected: `9 tests, 0 failures`.

- [ ] **Step 5: Commit**

```bash
cd ~/Projects/dotfiles
git add bin/lib/tmux-project-lib.sh tests/tmux-project-lib.bats
git commit -m "Add tmux-project pure helper functions with bats tests"
```

---

### Task 7: `tmux-project` — folder picker, session name, plain-mode layout

**Files:**
- Create: `~/Projects/dotfiles/bin/tmux-project`
- Test: `~/Projects/dotfiles/tests/tmux-project-plain.bats`

**Interfaces:**
- Consumes: `sanitize_session_name`, `default_session_name` from `bin/lib/tmux-project-lib.sh` (Task 6).
- Produces: a working `tmux-project [folder]` for the "no git" / "stay put" case — 3-pane layout, `@role=claude` tag on pane `1.1`, `TMUX_PROJECT_NO_ATTACH=1` env escape hatch for tests.
- Extended by: Task 8, which adds git branch/worktree handling in the same file.

- [ ] **Step 1: Write the failing integration test**

```bash
#!/usr/bin/env bats

setup() {
  FAKE_BIN="$(mktemp -d)"
  CLAUDE_LOG="$(mktemp)"
  cat > "$FAKE_BIN/claude" <<EOF
#!/usr/bin/env bash
echo "\$@" > "$CLAUDE_LOG"
sleep 300
EOF
  chmod +x "$FAKE_BIN/claude"

  cat > "$FAKE_BIN/nvim" <<'EOF'
#!/usr/bin/env bash
sleep 300
EOF
  chmod +x "$FAKE_BIN/nvim"

  # Custom template (no dots) so the raw basename already matches what
  # sanitize_session_name would produce — mktemp's default template
  # includes a literal "." that sanitize_session_name would strip.
  TEST_DIR="$(mktemp -d /tmp/tpplainXXXXXX)"
  SESSION="$(basename "$TEST_DIR")"
}

teardown() {
  tmux kill-session -t "$SESSION" 2>/dev/null || true
  rm -rf "$FAKE_BIN" "$TEST_DIR" "$CLAUDE_LOG"
}

@test "tmux-project on a plain (non-git) directory builds a 3-pane session" {
  PATH="$FAKE_BIN:$PATH" TMUX_PROJECT_NO_ATTACH=1 \
    bash -c "echo '' | '$BATS_TEST_DIRNAME/../bin/tmux-project' '$TEST_DIR'"

  run tmux has-session -t "$SESSION"
  [ "$status" -eq 0 ]

  pane_count="$(tmux list-panes -t "$SESSION" | wc -l)"
  [ "$pane_count" -eq 3 ]

  role="$(tmux show-options -p -t "${SESSION}:1.1" -v @role)"
  [ "$role" = "claude" ]

  run grep -- "-n $SESSION" "$CLAUDE_LOG"
  [ "$status" -eq 0 ]
}
```

- [ ] **Step 2: Run the test and confirm it fails**

Run: `bats ~/Projects/dotfiles/tests/tmux-project-plain.bats`
Expected: FAIL — `bin/tmux-project` does not exist yet.

- [ ] **Step 3: Write `bin/tmux-project`**

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/tmux-project-lib.sh"

PROJECTS_DIR="$HOME/Projects"

resolve_target_dir() {
  local arg="${1:-}"
  if [ -n "$arg" ]; then
    if [ -d "$PROJECTS_DIR/$arg" ]; then
      (cd "$PROJECTS_DIR/$arg" && pwd)
      return 0
    elif [ -d "$arg" ]; then
      (cd "$arg" && pwd)
      return 0
    else
      echo "No existe la carpeta: $arg" >&2
      return 1
    fi
  fi

  local choices
  choices="$(find "$PROJECTS_DIR" -mindepth 1 -maxdepth 1 -type d | sort)
$HOME"
  printf '%s\n' "$choices" | fzf --prompt="Proyecto> " --height=40% --reverse
}

TARGET_DIR="$(resolve_target_dir "${1:-}")"
[ -n "$TARGET_DIR" ] || { echo "No se eligió ninguna carpeta." >&2; exit 1; }

DEFAULT_NAME="$(default_session_name "$TARGET_DIR")"
read -r -p "Nombre de sesión [$DEFAULT_NAME]: " SESSION_LABEL
SESSION_LABEL="${SESSION_LABEL:-$DEFAULT_NAME}"
SESSION_NAME="$(sanitize_session_name "$SESSION_LABEL")"

LAUNCH_DIR="$TARGET_DIR"
WAIT_DIR=""
CLAUDE_ARGS=(-n "$SESSION_LABEL")

launch_layout() {
  local session="$1" dir="$2" wait_dir="$3"
  shift 3
  local claude_args=("$@")

  if tmux has-session -t "$session" 2>/dev/null; then
    echo "La sesión '$session' ya existe, reenganchando."
    return
  fi

  tmux new-session -d -s "$session" -c "$dir" -- claude "${claude_args[@]}"
  tmux set-option -p -t "${session}:1.1" @role claude

  tmux split-window -h -t "$session" -c "$dir"
  if [ -n "$wait_dir" ]; then
    tmux send-keys -t "$session" "until [ -d '$wait_dir' ]; do sleep 0.2; done; cd '$wait_dir' && nvim ." C-m
  else
    tmux send-keys -t "$session" "nvim ." C-m
  fi

  tmux split-window -v -t "$session" -c "$dir"
  if [ -n "$wait_dir" ]; then
    tmux send-keys -t "$session" "until [ -d '$wait_dir' ]; do sleep 0.2; done; cd '$wait_dir'" C-m
  fi

  tmux select-pane -t "${session}:1.1"
}

launch_layout "$SESSION_NAME" "$LAUNCH_DIR" "$WAIT_DIR" "${CLAUDE_ARGS[@]}"

if [ "${TMUX_PROJECT_NO_ATTACH:-}" != "1" ]; then
  if [ -n "${TMUX:-}" ]; then
    tmux switch-client -t "$SESSION_NAME"
  else
    tmux attach -t "$SESSION_NAME"
  fi
fi
```

```bash
chmod +x ~/Projects/dotfiles/bin/tmux-project
```

- [ ] **Step 4: Run the test and confirm it passes**

Run: `bats ~/Projects/dotfiles/tests/tmux-project-plain.bats`
Expected: `1 test, 0 failures`.

- [ ] **Step 5: Commit**

```bash
cd ~/Projects/dotfiles
git add bin/tmux-project tests/tmux-project-plain.bats
git commit -m "Add tmux-project plain-mode layout (folder picker, session name, 3 panes)"
```

---

### Task 8: `tmux-project` — git branch and worktree flow

**Files:**
- Modify: `~/Projects/dotfiles/bin/lib/tmux-project-lib.sh` (add `resolve_launch_plan`)
- Modify: `~/Projects/dotfiles/bin/tmux-project` (wire in git detection, branch/worktree prompts, `resolve_launch_plan`, and the `git worktree add`/`checkout` side effects)
- Test: `~/Projects/dotfiles/tests/tmux-project-lib.bats` (append unit tests for `resolve_launch_plan`)
- Test: `~/Projects/dotfiles/tests/tmux-project-git.bats`

**Interfaces:**
- Consumes: `native_worktree_path`, `slugify` (Task 6); the `launch_layout` function and `TARGET_DIR`/`SESSION_NAME`/`SESSION_LABEL` variables from Task 7.
- Produces: `resolve_launch_plan(is_git, repo_root, target_dir, branch_mode, chosen_branch, worktree_mode, session_label) -> 3 lines on stdout`: `LAUNCH_DIR`, `WAIT_DIR` (may be empty), and `CLAUDE_ARGS` joined with `\x1f`.

- [ ] **Step 1: Write the failing unit tests for `resolve_launch_plan`**

Append to `tests/tmux-project-lib.bats`:

```bash

@test "resolve_launch_plan: rama nueva + worktree usa el flag nativo y arma wait_dir" {
  run resolve_launch_plan 1 "/repo" "/repo" "Rama nueva" "feature-x" "Sí" "mi-sesion"
  [ "$status" -eq 0 ]
  mapfile -t lines <<< "$output"
  [ "${lines[0]}" = "/repo" ]
  [ "${lines[1]}" = "/repo/.claude/worktrees/feature-x" ]
  [[ "${lines[2]}" == *"--worktree"*"feature-x"* ]]
}

@test "resolve_launch_plan: rama nueva sin worktree se queda en el repo, sin wait_dir" {
  run resolve_launch_plan 1 "/repo" "/repo" "Rama nueva" "feature-x" "No" "mi-sesion"
  [ "$status" -eq 0 ]
  mapfile -t lines <<< "$output"
  [ "${lines[0]}" = "/repo" ]
  [ "${lines[1]}" = "" ]
}

@test "resolve_launch_plan: rama existente + worktree apunta al path del worktree manual" {
  run resolve_launch_plan 1 "/repo" "/repo" "Rama existente" "bugfix-123" "Sí" "mi-sesion"
  [ "$status" -eq 0 ]
  mapfile -t lines <<< "$output"
  [ "${lines[0]}" = "/repo/.claude/worktrees/bugfix-123" ]
  [ "${lines[1]}" = "" ]
}

@test "resolve_launch_plan: rama existente sin worktree se queda en el repo" {
  run resolve_launch_plan 1 "/repo" "/repo" "Rama existente" "bugfix-123" "No" "mi-sesion"
  [ "$status" -eq 0 ]
  mapfile -t lines <<< "$output"
  [ "${lines[0]}" = "/repo" ]
  [ "${lines[1]}" = "" ]
}

@test "resolve_launch_plan: carpeta sin git ignora rama/worktree" {
  run resolve_launch_plan 0 "" "/home/juanpablo" "" "" "No" "home"
  [ "$status" -eq 0 ]
  mapfile -t lines <<< "$output"
  [ "${lines[0]}" = "/home/juanpablo" ]
  [ "${lines[1]}" = "" ]
}
```

- [ ] **Step 2: Run and confirm the new tests fail**

Run: `bats ~/Projects/dotfiles/tests/tmux-project-lib.bats`
Expected: the 5 new tests FAIL — `resolve_launch_plan: command not found`.

- [ ] **Step 3: Add `resolve_launch_plan` to `bin/lib/tmux-project-lib.sh`**

Append to the file:

```bash

# resolve_launch_plan <is_git 0|1> <repo_root> <target_dir> <branch_mode> \
#                      <chosen_branch> <worktree_mode Sí|No> <session_label>
# Prints 3 lines: LAUNCH_DIR, WAIT_DIR (may be empty), CLAUDE_ARGS (joined
# with \x1f so callers can split reliably even if an arg has spaces).
resolve_launch_plan() {
  local is_git="$1" repo_root="$2" target_dir="$3" branch_mode="$4" \
        chosen_branch="$5" worktree_mode="$6" session_label="$7"

  local launch_dir="$target_dir"
  local wait_dir=""
  local claude_args=(-n "$session_label")

  if [ "$is_git" -eq 1 ]; then
    case "$branch_mode" in
      "Rama nueva")
        # Defensively re-slugify here too (not just at the caller) so this
        # function's own contract holds regardless of caller discipline —
        # WAIT_DIR ends up single-quoted into a tmux send-keys string in
        # launch_layout, so keeping it alnum+dash-only end-to-end matters.
        local safe_branch
        safe_branch="$(slugify "$chosen_branch")"
        if [ "$worktree_mode" = "Sí" ]; then
          claude_args+=(--worktree "$safe_branch")
          launch_dir="$repo_root"
          wait_dir="$(native_worktree_path "$repo_root" "$safe_branch")"
        fi
        ;;
      "Rama existente")
        if [ "$worktree_mode" = "Sí" ]; then
          launch_dir="$(native_worktree_path "$repo_root" "$(slugify "$chosen_branch")")"
        else
          launch_dir="$repo_root"
        fi
        ;;
    esac
  fi

  printf '%s\n' "$launch_dir"
  printf '%s\n' "$wait_dir"
  printf '%s\x1f' "${claude_args[@]}"
  printf '\n'
}
```

- [ ] **Step 4: Run and confirm all unit tests pass**

Run: `bats ~/Projects/dotfiles/tests/tmux-project-lib.bats`
Expected: `14 tests, 0 failures`.

- [ ] **Step 5: Write the failing integration test for the git flow**

```bash
#!/usr/bin/env bats

setup() {
  FAKE_BIN="$(mktemp -d)"
  CLAUDE_LOG="$(mktemp)"
  FZF_QUEUE="$(mktemp)"

  cat > "$FAKE_BIN/claude" <<EOF
#!/usr/bin/env bash
echo "\$@" > "$CLAUDE_LOG"
sleep 300
EOF
  chmod +x "$FAKE_BIN/claude"

  cat > "$FAKE_BIN/nvim" <<'EOF'
#!/usr/bin/env bash
sleep 300
EOF
  chmod +x "$FAKE_BIN/nvim"

  # fzf normally reads its candidate list from stdin but its interactive
  # picker needs a real TTY, which bats doesn't provide. This shim keeps
  # the candidate-list contract (drains stdin) but returns answers from a
  # queue file instead of prompting — one line consumed per invocation, in
  # the same order bin/tmux-project calls fzf (branch mode, then chosen
  # branch, then worktree mode).
  cat > "$FAKE_BIN/fzf" <<EOF
#!/usr/bin/env bash
cat >/dev/null
head -n1 "$FZF_QUEUE"
sed -i '1d' "$FZF_QUEUE"
EOF
  chmod +x "$FAKE_BIN/fzf"

  # Custom template (no dots), same reasoning as tmux-project-plain.bats.
  # These tests only exercise "Rama existente" paths (never --worktree via
  # the native flag), so the fake claude never needs to simulate worktree
  # creation — that path is covered by the manual checklist in Task 16.
  REPO_DIR="$(mktemp -d /tmp/tpgitXXXXXX)"
  git -C "$REPO_DIR" init -q
  git -C "$REPO_DIR" config user.email test@example.com
  git -C "$REPO_DIR" config user.name test
  git -C "$REPO_DIR" commit -q --allow-empty -m "initial"
  git -C "$REPO_DIR" checkout -q -b feature-existing
  git -C "$REPO_DIR" commit -q --allow-empty -m "work on feature-existing"
  git -C "$REPO_DIR" checkout -q master 2>/dev/null || git -C "$REPO_DIR" checkout -q main

  SESSION="$(basename "$REPO_DIR")"
}

teardown() {
  tmux kill-session -t "$SESSION" 2>/dev/null || true
  rm -rf "$FAKE_BIN" "$REPO_DIR" "$CLAUDE_LOG" "$FZF_QUEUE"
}

@test "rama existente sin worktree hace checkout real en el repo" {
  printf 'Rama existente\nfeature-existing\nNo\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" TMUX_PROJECT_NO_ATTACH=1 \
    bash -c "echo '' | '$BATS_TEST_DIRNAME/../bin/tmux-project' '$REPO_DIR'"

  run git -C "$REPO_DIR" branch --show-current
  [ "$output" = "feature-existing" ]
}

@test "rama existente con worktree crea un worktree real en .claude/worktrees" {
  printf 'Rama existente\nfeature-existing\nSí\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" TMUX_PROJECT_NO_ATTACH=1 \
    bash -c "echo '' | '$BATS_TEST_DIRNAME/../bin/tmux-project' '$REPO_DIR'"

  [ -d "$REPO_DIR/.claude/worktrees/feature-existing" ]
  run git -C "$REPO_DIR/.claude/worktrees/feature-existing" branch --show-current
  [ "$output" = "feature-existing" ]
}

@test "rama nueva sin worktree crea la rama real en el repo principal" {
  # Unlike "Rama existente", the new branch's name comes from a `read -r -p`
  # prompt (real stdin), not fzf — only BRANCH_MODE and WORKTREE_MODE go
  # through the fzf queue here.
  printf 'Rama nueva\nNo\n' > "$FZF_QUEUE"
  PATH="$FAKE_BIN:$PATH" TMUX_PROJECT_NO_ATTACH=1 \
    bash -c "printf '\nbrand-new-feature\n' | '$BATS_TEST_DIRNAME/../bin/tmux-project' '$REPO_DIR'"

  run git -C "$REPO_DIR" branch --show-current
  [ "$output" = "brand-new-feature" ]
}
```

- [ ] **Step 6: Run and confirm it fails**

Run: `bats ~/Projects/dotfiles/tests/tmux-project-git.bats`
Expected: FAIL — `bin/tmux-project` doesn't prompt for branch/worktree yet, so the piped answers land in the wrong prompts and the assertions don't hold.

- [ ] **Step 7: Wire git detection and the branch/worktree prompts into `bin/tmux-project`**

Replace the block between the `SESSION_NAME=...` line and the `launch_layout "$SESSION_NAME" ...` call with:

```bash
IS_GIT=0
REPO_ROOT=""
BRANCH_MODE=""
CHOSEN_BRANCH=""
WORKTREE_MODE="No"

if is_git_repo "$TARGET_DIR"; then
  IS_GIT=1
  REPO_ROOT="$(git -C "$TARGET_DIR" rev-parse --show-toplevel)"

  BRANCH_MODE="$(printf '%s\n' "Rama nueva" "Rama existente" "Quedarme en la rama actual" \
    | fzf --prompt="Rama> " --height=40% --reverse)"
  [ -n "$BRANCH_MODE" ] || { echo "No se eligió modo de rama." >&2; exit 1; }

  case "$BRANCH_MODE" in
    "Rama existente")
      CHOSEN_BRANCH="$(git -C "$REPO_ROOT" branch --format='%(refname:short)' \
        | fzf --prompt="Elegí rama> " --height=40% --reverse)"
      [ -n "$CHOSEN_BRANCH" ] || { echo "No se eligió rama." >&2; exit 1; }
      ;;
    "Rama nueva")
      read -r -p "Nombre para la rama/worktree nueva [$SESSION_NAME]: " NEW_BRANCH_NAME
      CHOSEN_BRANCH="$(slugify "${NEW_BRANCH_NAME:-$SESSION_NAME}")"
      ;;
  esac

  if [ "$BRANCH_MODE" != "Quedarme en la rama actual" ]; then
    WORKTREE_MODE="$(printf '%s\n' "Sí" "No" | fzf --prompt="¿Worktree?> " --height=40% --reverse)"
    [ -n "$WORKTREE_MODE" ] || { echo "No se eligió si usar worktree." >&2; exit 1; }
  fi
fi

mapfile -t PLAN < <(resolve_launch_plan "$IS_GIT" "$REPO_ROOT" "$TARGET_DIR" \
  "$BRANCH_MODE" "$CHOSEN_BRANCH" "$WORKTREE_MODE" "$SESSION_LABEL")
LAUNCH_DIR="${PLAN[0]}"
WAIT_DIR="${PLAN[1]}"
IFS=$'\x1f' read -r -a CLAUDE_ARGS <<< "${PLAN[2]}"

if [ "$IS_GIT" -eq 1 ] && [ "$BRANCH_MODE" = "Rama existente" ]; then
  if [ "$WORKTREE_MODE" = "Sí" ]; then
    if [ ! -d "$LAUNCH_DIR" ]; then
      git -C "$REPO_ROOT" worktree add "$LAUNCH_DIR" "$CHOSEN_BRANCH"
    fi
  else
    git -C "$REPO_ROOT" checkout "$CHOSEN_BRANCH"
  fi
elif [ "$IS_GIT" -eq 1 ] && [ "$BRANCH_MODE" = "Rama nueva" ] && [ "$WORKTREE_MODE" = "No" ]; then
  # The native --worktree flow (handled entirely by resolve_launch_plan +
  # claude itself) covers "Rama nueva" + worktree "Sí". This is the only
  # remaining case where WE must create the branch: a brand new branch,
  # checked out directly in the main checkout, no worktree isolation.
  git -C "$REPO_ROOT" checkout -b "$CHOSEN_BRANCH"
fi
```

This replaces the Task 7 block that set `LAUNCH_DIR="$TARGET_DIR"` / `WAIT_DIR=""` / `CLAUDE_ARGS=(-n "$SESSION_LABEL")` directly — those are now computed by `resolve_launch_plan`.

**Note on the four "Rama nueva"/"Rama existente" × worktree combinations** — this is the full matrix, so it's unambiguous:
- Rama nueva + worktree Sí → `resolve_launch_plan` passes `--worktree` to `claude`; Claude Code itself creates the branch and worktree. No manual git command.
- Rama nueva + worktree No → the `elif` above: `git checkout -b` in the main checkout.
- Rama existente + worktree Sí → the `if` above: `git worktree add` onto the existing branch.
- Rama existente + worktree No → the `if` above: plain `git checkout`.

- [ ] **Step 8: Run the integration tests and confirm they pass**

Run: `bats ~/Projects/dotfiles/tests/tmux-project-git.bats`
Expected: `3 tests, 0 failures`.

Run: `bats ~/Projects/dotfiles/tests/tmux-project-plain.bats ~/Projects/dotfiles/tests/tmux-project-lib.bats`
Expected: all still passing (no regressions in the plain-mode or unit tests).

- [ ] **Step 9: Commit**

```bash
cd ~/Projects/dotfiles
git add bin/tmux-project bin/lib/tmux-project-lib.sh tests/tmux-project-lib.bats tests/tmux-project-git.bats
git commit -m "Add git branch/worktree flow to tmux-project"
```

---

### Task 9: neovim — lazy.nvim bootstrap, options, keymaps skeleton

**Files:**
- Create: `~/Projects/dotfiles/nvim/init.lua`
- Create: `~/Projects/dotfiles/nvim/lua/user/options.lua`
- Create: `~/Projects/dotfiles/nvim/lua/user/lazy-bootstrap.lua`
- Create: `~/Projects/dotfiles/nvim/lua/user/keymaps.lua`

**Interfaces:**
- Produces: `require("lazy").setup("user.plugins", ...)` — every file dropped under `lua/user/plugins/` from Task 10 onward is auto-loaded as a plugin spec.

- [ ] **Step 1: Write `nvim/lua/user/options.lua`**

```lua
local opt = vim.opt

vim.g.mapleader = " "
vim.g.maplocalleader = " "

opt.number = true
opt.relativenumber = true
opt.mouse = "a"
opt.clipboard = "unnamedplus"
opt.breakindent = true
opt.undofile = true
opt.ignorecase = true
opt.smartcase = true
opt.signcolumn = "yes"
opt.updatetime = 250
opt.timeoutlen = 300
opt.splitright = true
opt.splitbelow = true
opt.termguicolors = true
opt.scrolloff = 8
opt.expandtab = true
opt.shiftwidth = 2
opt.tabstop = 2
```

- [ ] **Step 2: Write `nvim/lua/user/lazy-bootstrap.lua`**

```lua
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.loop.fs_stat(lazypath) then
  vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable",
    lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup("user.plugins", {
  install = { colorscheme = { "catppuccin" } },
})
```

- [ ] **Step 3: Write `nvim/lua/user/keymaps.lua`**

```lua
local map = vim.keymap.set

map("n", "<leader>e", "<cmd>NvimTreeToggle<cr>", { desc = "Explorador de archivos" })
map("n", "<leader>ff", "<cmd>Telescope find_files<cr>", { desc = "Buscar archivos" })
map("n", "<leader>fg", "<cmd>Telescope live_grep<cr>", { desc = "Buscar texto" })
map("n", "<leader>fb", "<cmd>Telescope buffers<cr>", { desc = "Buffers abiertos" })
map("n", "<leader>fh", "<cmd>Telescope help_tags<cr>", { desc = "Ayuda" })
```

- [ ] **Step 4: Write `nvim/init.lua`**

```lua
require("user.options")
require("user.lazy-bootstrap")
require("user.keymaps")
```

- [ ] **Step 5: Verify neovim starts (no plugins declared yet)**

Run: `nvim --headless "+qa"`
Expected: exit code 0. lazy.nvim will print `Error in .../init.lua: No
specs found for module "user.plugins"` — that's expected and harmless at
this point in the plan: `lua/user/plugins/` is empty until Task 10 adds
its first file, and lazy.nvim's directory-import has nothing to find yet.
This message disappears on its own once Task 10 lands; nothing to fix here.

- [ ] **Step 6: Commit**

```bash
cd ~/Projects/dotfiles
git add nvim/init.lua nvim/lua/user/options.lua nvim/lua/user/lazy-bootstrap.lua nvim/lua/user/keymaps.lua
git commit -m "Add neovim lazy.nvim bootstrap and base options"
```

---

### Task 10: neovim — colorscheme, lualine, which-key

**Files:**
- Create: `~/Projects/dotfiles/nvim/lua/user/plugins/colorscheme.lua`
- Create: `~/Projects/dotfiles/nvim/lua/user/plugins/ui.lua`

**Interfaces:**
- Consumes: `lazy.nvim` directory-import from Task 9.
- Produces: `catppuccin` colorscheme active (mocha flavour — `vim.g.colors_name` will read `catppuccin-mocha`, see Step 3). Task 15's WezTerm config independently sets its own built-in `"Catppuccin Mocha"` scheme by name — it doesn't read nvim's `colors_name` — so the "consistency" between the two is about both using the same Catppuccin Mocha palette, not a literal shared string.

- [ ] **Step 1: Write `nvim/lua/user/plugins/colorscheme.lua`**

```lua
return {
  "catppuccin/nvim",
  name = "catppuccin",
  priority = 1000,
  opts = { flavour = "mocha" },
  config = function(_, opts)
    require("catppuccin").setup(opts)
    vim.cmd.colorscheme("catppuccin")
  end,
}
```

- [ ] **Step 2: Write `nvim/lua/user/plugins/ui.lua`**

```lua
return {
  {
    "nvim-lualine/lualine.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    opts = {
      -- catppuccin.nvim ships per-flavour lualine themes (catppuccin-mocha,
      -- -latte, ...); there is no bare "catppuccin" theme file.
      options = { theme = "catppuccin-mocha", globalstatus = true },
    },
  },
  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    opts = {},
  },
}
```

**Correction (found by the final whole-branch review):** the lualine theme
was `"catppuccin"`, which does not exist — catppuccin.nvim only ships
flavour-qualified `lua/lualine/themes/catppuccin-{mocha,latte,frappe,
macchiato}.lua`. lualine printed `Theme \`catppuccin\` not found, falling
back to \`auto\`` on every single startup.

Run: `nvim --headless -c 'lua require("lazy").load({plugins={"lualine.nvim"}})' -c 'lua vim.wait(2500)' -c 'lua print("notices: "..vim.fn.exists(":LualineNotices"))' -c 'qa!'`
Expected: `notices: 0` — lualine only defines `:LualineNotices` when it has
config problems to report, so `0` means a clean config. (Before the fix this
printed `1`, and `:LualineNotices` showed the theme-not-found warning.)

- [ ] **Step 3: Verify plugins install and load headlessly**

Run: `nvim --headless "+Lazy! sync" "+qa"`
Expected: exit code 0.

Run: `nvim --headless -c "lua print(vim.g.colors_name)" -c "qa" 2>&1`
Expected: prints `catppuccin-mocha` — catppuccin.nvim sets `vim.g.colors_name`
to the flavour-qualified name (`catppuccin-<flavour>`) even though the
plugin/colorscheme call itself is just `"catppuccin"`; that's the plugin's
own designed behavior, not a bug.

- [ ] **Step 4: Commit**

```bash
cd ~/Projects/dotfiles
git add nvim/lua/user/plugins/colorscheme.lua nvim/lua/user/plugins/ui.lua
git commit -m "Add neovim colorscheme, lualine, which-key"
```

---

### Task 11: neovim — telescope, treesitter, nvim-tree

**Correction (found during execution):** the rewritten `nvim-treesitter`
(see the treesitter.lua correction in Step 2 below) compiles parsers by
shelling out to a standalone `tree-sitter` CLI binary — the old API
compiled parsers itself via `cc` directly and didn't need this. Without
it, `require('nvim-treesitter').install{...}` downloads parser source but
every compile fails with `ENOENT: no such file or directory (cmd):
'tree-sitter'`, and only languages neovim ships a parser for out of the
box (lua, vim, markdown, query, C) actually get highlighting — everything
else (typescript, javascript, json, bash, sql: this project's actual
stack) silently gets none. Verified directly on this machine. `npm
install -g` needs sudo here (`npm config get prefix` is `/usr/local`,
not user-writable) so this installs the same way Task 2 installed neovim:
a prebuilt GitHub release binary into `~/.local/bin`, no sudo.

**Files:**
- Create: `~/Projects/dotfiles/packages/install-tree-sitter-cli.sh`
- Create: `~/Projects/dotfiles/nvim/lua/user/plugins/telescope.lua`
- Create: `~/Projects/dotfiles/nvim/lua/user/plugins/treesitter.lua`
- Create: `~/Projects/dotfiles/nvim/lua/user/plugins/nvim-tree.lua`

**Interfaces:**
- Consumes: `<leader>ff`/`<leader>fg`/`<leader>fb`/`<leader>fh`/`<leader>e` keymaps already bound in Task 9's `keymaps.lua` (they reference `:Telescope ...` and `:NvimTreeToggle`, which only resolve once these plugins load).

- [ ] **Step 0: Write and run `packages/install-tree-sitter-cli.sh`**

```bash
#!/usr/bin/env bash
set -euo pipefail

LATEST_JSON="$(curl -fsSL https://api.github.com/repos/tree-sitter/tree-sitter/releases/latest)"
ASSET_URL="$(printf '%s' "$LATEST_JSON" \
  | grep -o '"browser_download_url": *"[^"]*tree-sitter-linux-x64\.gz"' \
  | sed -E 's/.*"(https[^"]+)"/\1/')"

if [ -z "$ASSET_URL" ]; then
  echo "No encontré el asset tree-sitter-linux-x64.gz en el último release." >&2
  echo "Revisá manualmente: https://github.com/tree-sitter/tree-sitter/releases/latest" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

curl -fsSL -o "$TMP_DIR/tree-sitter.gz" "$ASSET_URL"
mkdir -p "$HOME/.local/bin"
gunzip -c "$TMP_DIR/tree-sitter.gz" > "$HOME/.local/bin/tree-sitter"
chmod +x "$HOME/.local/bin/tree-sitter"

echo "Instalado: $("$HOME/.local/bin/tree-sitter" --version)"
```

```bash
chmod +x ~/Projects/dotfiles/packages/install-tree-sitter-cli.sh
~/Projects/dotfiles/packages/install-tree-sitter-cli.sh
hash -r && which tree-sitter && tree-sitter --version
```

Expected: `which tree-sitter` resolves to `~/.local/bin/tree-sitter`, and
`--version` prints a real version string.

- [ ] **Step 1: Write `nvim/lua/user/plugins/telescope.lua`**

```lua
return {
  "nvim-telescope/telescope.nvim",
  branch = "0.1.x",
  dependencies = {
    "nvim-lua/plenary.nvim",
    {
      "nvim-telescope/telescope-fzf-native.nvim",
      build = "make",
    },
  },
  config = function()
    local telescope = require("telescope")
    telescope.setup({})
    telescope.load_extension("fzf")
  end,
}
```

- [ ] **Step 2: Write `nvim/lua/user/plugins/treesitter.lua`**

**Correction (found during execution):** the original design used the old
`nvim-treesitter.configs` / `opts = { ensure_installed = ..., highlight =
{ enable = true }, ... }` API. `nvim-treesitter`'s default branch is now
`main`, a full API rewrite — `nvim-treesitter.configs` no longer exists
(verified: it errors on every neovim startup with "module
'nvim-treesitter.configs' not found"; confirmed against the plugin's own
current README). The real API installs parsers via
`require('nvim-treesitter').install{...}` and turns on highlighting per
filetype via `vim.treesitter.start()` in a `FileType` autocmd; indentation
is a separate opt-in `indentexpr` line. The old `incremental_selection`
module was removed entirely in the rewrite (not replaced) — dropped here
rather than chased, since `flash.nvim` (Task 12) already covers fast
in-buffer navigation and nothing else in this plan depends on it.

```lua
local ensure_installed = { "lua", "typescript", "tsx", "javascript", "json", "bash", "markdown", "sql" }
-- Parser names and neovim FileType values aren't 1:1 — the bash parser
-- covers both "sh" and "bash" filetypes, but "bash" alone as a pattern
-- never matches a real .sh file (its filetype is "sh"). Same story for
-- .tsx: the tsx *parser* is named "tsx", but neovim's real filetype for a
-- .tsx buffer is "typescriptreact" — "tsx" alone never matches.
local filetypes = { "lua", "typescript", "typescriptreact", "javascript", "json", "sh", "bash", "markdown", "sql" }

return {
  "nvim-treesitter/nvim-treesitter",
  build = ":TSUpdate",
  config = function()
    require("nvim-treesitter").install(ensure_installed)

    vim.api.nvim_create_autocmd("FileType", {
      pattern = filetypes,
      callback = function()
        vim.treesitter.start()
        vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
      end,
    })
  end,
}
```

- [ ] **Step 3: Write `nvim/lua/user/plugins/nvim-tree.lua`**

```lua
return {
  "nvim-tree/nvim-tree.lua",
  dependencies = { "nvim-tree/nvim-web-devicons" },
  opts = {
    view = { width = 32 },
    renderer = { group_empty = true },
  },
}
```

- [ ] **Step 4: Verify install, that `telescope-fzf-native` built successfully, and that treesitter actually starts with no errors**

Run: `nvim --headless "+Lazy! sync" "+qa" 2>&1 | tee /tmp/lazy-sync.log; grep -E "Error in|ENOENT|tree-sitter build" /tmp/lazy-sync.log`
Expected: `nvim` exits 0, and the `grep` finds nothing (exit 1, no match) —
exit code 0 alone isn't enough evidence (a broken plugin `config` function,
or a parser compile failure, can both still leave `nvim` exiting 0 while
printing errors).

Run: `ls ~/.local/share/nvim/lazy/telescope-fzf-native.nvim/build/libfzf.so`
Expected: file exists (confirms `make` succeeded using the `gcc`/`make` already on this machine).

Run a **non-bundled** parser, not `lua` — neovim ships a lua parser built
into the binary itself, so a lua-only check can pass even if parser
compilation is completely broken (this is exactly how the missing
`tree-sitter` CLI slipped through the first time):

```bash
printf '#!/usr/bin/env bash\necho hi\n' > /tmp/check.sh
nvim --headless /tmp/check.sh -c "lua vim.wait(200)" -c "lua print(vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil)" -c "qa" 2>&1
```

Expected: prints `true` — confirms the `bash` parser (which does need the
`tree-sitter` CLI to compile) actually built and is highlighting.

Also check `.tsx` specifically — its filetype (`typescriptreact`) differs
from its parser name (`tsx`) the same way `.sh`'s filetype differs from
the `bash` parser name, and this project's actual codebase (`aical/app`)
is full of `.tsx` files:

```bash
printf 'export default function X() { return null }\n' > /tmp/check.tsx
nvim --headless /tmp/check.tsx -c "lua vim.wait(200)" -c "lua print(vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil)" -c "qa" 2>&1
```

Expected: prints `true`.

- [ ] **Step 5: Commit**

```bash
cd ~/Projects/dotfiles
git add packages/install-tree-sitter-cli.sh nvim/lua/user/plugins/telescope.lua nvim/lua/user/plugins/treesitter.lua nvim/lua/user/plugins/nvim-tree.lua
git commit -m "Add neovim telescope, treesitter, nvim-tree"
```

---

### Task 12: neovim — flash.nvim and smart-splits.nvim

**Files:**
- Create: `~/Projects/dotfiles/nvim/lua/user/plugins/flash.lua`
- Create: `~/Projects/dotfiles/nvim/lua/user/plugins/smart-splits.lua`

**Interfaces:**
- Consumes: the tmux-side `Ctrl+h/j/k/l` bindings from Task 5 — those and this task's nvim-side bindings must use the same keys to form one seamless bridge.

- [ ] **Step 1: Write `nvim/lua/user/plugins/flash.lua`**

```lua
return {
  "folke/flash.nvim",
  event = "VeryLazy",
  opts = {},
  keys = {
    { "s", mode = { "n", "x", "o" }, function() require("flash").jump() end, desc = "Flash" },
    { "S", mode = { "n", "x", "o" }, function() require("flash").treesitter() end, desc = "Flash Treesitter" },
  },
}
```

- [ ] **Step 2: Write `nvim/lua/user/plugins/smart-splits.lua`**

```lua
return {
  "mrjones2014/smart-splits.nvim",
  lazy = false,
  keys = {
    { "<C-h>", function() require("smart-splits").move_cursor_left() end, desc = "Pane a la izquierda" },
    { "<C-j>", function() require("smart-splits").move_cursor_down() end, desc = "Pane abajo" },
    { "<C-k>", function() require("smart-splits").move_cursor_up() end, desc = "Pane arriba" },
    { "<C-l>", function() require("smart-splits").move_cursor_right() end, desc = "Pane a la derecha" },
  },
}
```

- [ ] **Step 3: Verify install**

Run: `nvim --headless "+Lazy! sync" "+qa"`
Expected: exit code 0.

Run: `nvim --headless -c "lua print(pcall(require, 'smart-splits'))" -c "qa" 2>&1`
Expected: prints `true`.

- [ ] **Step 4: Commit**

```bash
cd ~/Projects/dotfiles
git add nvim/lua/user/plugins/flash.lua nvim/lua/user/plugins/smart-splits.lua
git commit -m "Add neovim flash.nvim and smart-splits.nvim"
```

---

### Task 13: neovim — LSP stack (mason, lspconfig, blink.cmp, conform, gitsigns)

**Files:**
- Create: `~/Projects/dotfiles/nvim/lua/user/plugins/lsp.lua`
- Create: `~/Projects/dotfiles/nvim/lua/user/plugins/completion.lua`
- Create: `~/Projects/dotfiles/nvim/lua/user/plugins/conform.lua`
- Create: `~/Projects/dotfiles/nvim/lua/user/plugins/gitsigns.lua`

**Interfaces:**
- Produces: `gd`, `gr`, `K`, `<leader>rn`, `<leader>ca` LSP keymaps. Servers pre-declared: `ts_ls`, `eslint`, `jsonls`, `bashls`, `lua_ls` (matches `aical/app`'s TypeScript/React Native stack plus Lua for editing this config).

- [ ] **Step 1: Write `nvim/lua/user/plugins/completion.lua`**

```lua
return {
  "saghen/blink.cmp",
  version = "*",
  opts = {
    keymap = { preset = "default" },
    appearance = { nerd_font_variant = "mono" },
    completion = { documentation = { auto_show = true } },
  },
}
```

- [ ] **Step 2: Write `nvim/lua/user/plugins/lsp.lua`**

**Correction (found before dispatch, by checking upstream docs after the
Task 11 API-drift pattern):** the original design used
`require('lspconfig')[server].setup(opts)`. `nvim-lspconfig`'s own current
README states that "framework" is deprecated in favor of neovim core's own
`vim.lsp.config()` / `vim.lsp.enable()` (added in neovim 0.11 — this
machine runs 0.12.4). `mason-lspconfig.nvim` has also changed alongside
it: as of its current version, it automatically calls `vim.lsp.enable()`
for every server named in `ensure_installed` — no manual per-server setup
loop needed at all. Capabilities (for `blink.cmp` completion) are set once
for every server via `vim.lsp.config("*", { capabilities = ... })`, and
the `gd`/`gr`/`K`/etc. keymaps move into an `LspAttach` autocmd (buffer-
local, only bound once a server actually attaches — more correct than the
original's unconditional global keymaps, which would have bound even with
no LSP running).

```lua
return {
  {
    "mason-org/mason.nvim",
    opts = {},
  },
  {
    "neovim/nvim-lspconfig",
    dependencies = { "saghen/blink.cmp" },
    config = function()
      vim.lsp.config("*", {
        capabilities = require("blink.cmp").get_lsp_capabilities(),
      })

      vim.api.nvim_create_autocmd("LspAttach", {
        callback = function(args)
          local opts = { buffer = args.buf }
          vim.keymap.set("n", "gd", vim.lsp.buf.definition, vim.tbl_extend("force", opts, { desc = "Ir a definición" }))
          vim.keymap.set("n", "gr", vim.lsp.buf.references, vim.tbl_extend("force", opts, { desc = "Referencias" }))
          vim.keymap.set("n", "K", vim.lsp.buf.hover, vim.tbl_extend("force", opts, { desc = "Documentación" }))
          vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, vim.tbl_extend("force", opts, { desc = "Renombrar símbolo" }))
          vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action, vim.tbl_extend("force", opts, { desc = "Code action" }))
        end,
      })
    end,
  },
  {
    "mason-org/mason-lspconfig.nvim",
    dependencies = { "mason-org/mason.nvim", "neovim/nvim-lspconfig" },
    opts = {
      ensure_installed = { "ts_ls", "eslint", "jsonls", "bashls", "lua_ls" },
    },
  },
}
```

Note the `dependencies` ordering: `mason-lspconfig.nvim` depends on
`neovim/nvim-lspconfig`, so lazy.nvim configures `nvim-lspconfig` (which
sets the `"*"` capabilities default) before `mason-lspconfig.nvim` runs
its `opts` and auto-enables servers. If Step 5's verification below shows
completion capabilities aren't actually reaching an attached server,
that ordering assumption is the first thing to check.

- [ ] **Step 3: Write `nvim/lua/user/plugins/conform.lua`**

```lua
return {
  "stevearc/conform.nvim",
  event = "BufWritePre",
  opts = {
    format_on_save = { timeout_ms = 1000, lsp_fallback = true },
    formatters_by_ft = {
      lua = { "stylua" },
      javascript = { "prettier" },
      typescript = { "prettier" },
      typescriptreact = { "prettier" },
      json = { "prettier" },
    },
  },
}
```

- [ ] **Step 4: Write `nvim/lua/user/plugins/gitsigns.lua`**

```lua
return {
  "lewis6991/gitsigns.nvim",
  opts = {
    current_line_blame = true,
  },
}
```

- [ ] **Step 5: Verify install, that Mason actually installs the servers, and that one of them actually attaches to a real buffer**

Run: `nvim --headless "+Lazy! sync" "+qa" 2>&1 | grep -E "Error in|ENOENT|error:"`
Expected: no match (exit code alone isn't sufficient evidence — see Task 11).

Run: `nvim --headless "+LspInstall ts_ls eslint jsonls bashls lua_ls" "+qa"`
Expected: exit code 0 (Mason downloads and installs each server; takes a minute the first time). Use `:LspInstall`, not `:MasonInstall` — Mason's own install command wants Mason package names (`typescript-language-server`, ...), not lspconfig server names; `:LspInstall` is `mason-lspconfig.nvim`'s command that does that translation.

Run: `ls ~/.local/share/nvim/mason/bin/`
Expected: lists `typescript-language-server`, `vscode-eslint-language-server`, `vscode-json-language-server`, `bash-language-server`, `lua-language-server`.

Installing isn't the same as attaching — confirm a server actually
attaches to a real buffer and that capabilities merged in correctly:

```bash
printf 'local function greet(name)\n  return "hi " .. name\nend\n' > /tmp/check.lua
nvim --headless /tmp/check.lua \
  -c "lua vim.wait(3000, function() return #vim.lsp.get_clients({bufnr = 0}) > 0 end)" \
  -c "lua local c = vim.lsp.get_clients({bufnr = 0})[1]; print(c and c.name or 'NO CLIENT ATTACHED')" \
  -c "lua local c = vim.lsp.get_clients({bufnr = 0})[1]; print(c and c.server_capabilities.completionProvider ~= nil)" \
  -c "qa" 2>&1
```

Expected: prints `lua_ls` (confirming a real client attached to the
buffer, not just that Mason downloaded a binary) then `true` (confirming
`blink.cmp`'s capabilities actually reached the server via the `"*"`
config — if this prints `false` or `nil`, the dependency-ordering
assumption in Step 2 is wrong and needs fixing).

- [ ] **Step 6: Commit**

```bash
cd ~/Projects/dotfiles
git add nvim/lua/user/plugins/lsp.lua nvim/lua/user/plugins/completion.lua nvim/lua/user/plugins/conform.lua nvim/lua/user/plugins/gitsigns.lua
git commit -m "Add neovim LSP stack: mason, lspconfig, blink.cmp, conform, gitsigns"
```

---

### Task 14: neovim → Claude bridge module

**Files:**
- Create: `~/Projects/dotfiles/nvim/lua/user/claude-bridge.lua`
- Modify: `~/Projects/dotfiles/nvim/lua/user/keymaps.lua` (add `<leader>c*` bindings)
- Test: `~/Projects/dotfiles/nvim/tests/claude_bridge_spec.lua`

**Interfaces:**
- Consumes: the `@role=claude` pane tag set by `bin/tmux-project` (Task 7/8).
- Produces: `M.format_reference(relpath, start_line, end_line) -> string`, `M.send_selection()`, `M.send_current_line()`, `M.send_file()`.

- [ ] **Step 1: Write the failing headless test**

```lua
-- nvim/tests/claude_bridge_spec.lua
-- Run from nvim/: nvim --headless -u NONE -c "set rtp+=." -c "luafile tests/claude_bridge_spec.lua"

local M = dofile(vim.fn.getcwd() .. "/lua/user/claude-bridge.lua")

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
print("OK: todos los tests de claude-bridge pasaron")
os.exit(0)
```

- [ ] **Step 2: Run it and confirm it fails**

Run: `cd ~/Projects/dotfiles/nvim && nvim --headless -u NONE -c "set rtp+=." -c "luafile tests/claude_bridge_spec.lua"`
Expected: an error — `lua/user/claude-bridge.lua` does not exist yet.

- [ ] **Step 3: Write `nvim/lua/user/claude-bridge.lua`**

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

local function find_claude_pane()
  if vim.env.TMUX == nil then
    return nil, "nvim no está corriendo dentro de tmux"
  end
  local result = vim.system(
    { "tmux", "list-panes", "-F", "#{pane_id} #{@role}" },
    { text = true }
  ):wait()
  if result.code ~= 0 then
    return nil, "no se pudo listar los panes de tmux"
  end
  for line in result.stdout:gmatch("[^\n]+") do
    local pane_id, role = line:match("^(%%%d+) (.*)$")
    if role == "claude" then
      return pane_id, nil
    end
  end
  return nil, "no encontré ningún pane con @role=claude en esta sesión"
end

local function send_to_claude(text)
  local pane_id, err = find_claude_pane()
  if not pane_id then
    vim.notify("claude-bridge: " .. err, vim.log.levels.WARN)
    return
  end
  vim.system({ "tmux", "send-keys", "-l", "-t", pane_id, text .. " " }):wait()
end

local function relative_path()
  return vim.fn.fnamemodify(vim.fn.expand("%"), ":.")
end

function M.send_selection()
  local start_line = vim.fn.line("v")
  local end_line = vim.fn.line(".")
  send_to_claude(M.format_reference(relative_path(), start_line, end_line))
end

function M.send_current_line()
  send_to_claude(M.format_reference(relative_path(), vim.fn.line(".")))
end

function M.send_file()
  send_to_claude(M.format_reference(relative_path()))
end

return M
```

- [ ] **Step 4: Run the test and confirm it passes**

Run: `cd ~/Projects/dotfiles/nvim && nvim --headless -u NONE -c "set rtp+=." -c "luafile tests/claude_bridge_spec.lua"`
Expected: prints `OK: todos los tests de claude-bridge pasaron`.

- [ ] **Step 5: Wire the keymaps into `nvim/lua/user/keymaps.lua`**

Append:

```lua

local bridge = require("user.claude-bridge")
map("v", "<leader>cs", function() bridge.send_selection() end, { desc = "Claude: enviar selección" })
map("n", "<leader>cl", function() bridge.send_current_line() end, { desc = "Claude: enviar línea" })
map("n", "<leader>cf", function() bridge.send_file() end, { desc = "Claude: enviar archivo" })
```

- [ ] **Step 6: Verify neovim still starts cleanly with the new keymaps**

Run: `nvim --headless "+qa"`
Expected: exit code 0, no error output.

- [ ] **Step 7: Commit**

```bash
cd ~/Projects/dotfiles
git add nvim/lua/user/claude-bridge.lua nvim/lua/user/keymaps.lua nvim/tests/claude_bridge_spec.lua
git commit -m "Add neovim to Claude bridge with headless tests"
```

---

### Task 15: WezTerm config

**Files:**
- Create: `~/Projects/dotfiles/wezterm/wezterm.lua`

**Interfaces:**
- Consumes: `~/.local/bin/tmux-project` (Task 7/8), the JetBrainsMono Nerd Font (Task 2). Not a code dependency on Task 10, just a palette-matching choice: WezTerm sets its own built-in `"Catppuccin Mocha"` scheme by name, independently of neovim's `colors_name` (`catppuccin-mocha`, see Task 10) — both happen to use the same flavour so the two apps look visually consistent.

- [ ] **Step 1: Write `wezterm/wezterm.lua`**

```lua
local wezterm = require("wezterm")

return {
  font = wezterm.font_with_fallback({ "JetBrainsMono Nerd Font" }),
  font_size = 12.0,
  color_scheme = "Catppuccin Mocha",
  enable_tab_bar = false,
  window_close_confirmation = "AlwaysPrompt",
  window_padding = { left = 4, right = 4, top = 4, bottom = 4 },
  keys = {
    {
      key = "p",
      mods = "SUPER",
      action = wezterm.action.SpawnCommandInNewWindow({
        args = { os.getenv("HOME") .. "/.local/bin/tmux-project" },
      }),
    },
  },
}
```

- [ ] **Step 2: Verify the config is valid**

**Correction (found during execution):** this WezTerm version (the Flatpak
install from Task 2) has no `show-config` subcommand — verified with
`flatpak run org.wezfurlong.wezterm --help`. Use `show-keys` instead: it
loads the config file (so any Lua error still surfaces) and additionally
prints the resolved keybindings, which doubles as confirmation that the
`Super+P` keybind actually parsed. `--config-file` is a *global* option —
it must come before the subcommand, not after (`show-keys --config-file
...` fails with "unexpected argument").

Run: `flatpak run org.wezfurlong.wezterm --config-file ~/Projects/dotfiles/wezterm/wezterm.lua show-keys | grep -i SUPER`
Expected: no Lua error on stderr, and one line reads
`SUPER p -> SpawnCommandInNewWindow(SpawnCommand ... args=["/home/juanpablo/.local/bin/tmux-project"])`.

- [ ] **Step 3: Commit**

```bash
cd ~/Projects/dotfiles
git add wezterm/wezterm.lua
git commit -m "Add WezTerm config"
```

---

### Task 16: README and end-to-end manual verification

**Files:**
- Create: `~/Projects/dotfiles/README.md`

**Interfaces:**
- None — this task is documentation plus a manual smoke test of the whole system against the real `aical` repo. It uses the real `claude` binary and attaches a real tmux client, so **run it yourself, interactively** — do not run it from an unattended agent.

- [ ] **Step 1: Write `README.md`**

**Correction (found by the final whole-branch review):** the setup sequence
never mentioned `packages/install-tree-sitter-cli.sh` (added in Task 11).
Without it, the rewritten nvim-treesitter cannot compile parsers, so
highlighting silently falls back to neovim's small set of bundled ones. It
must run before the neovim steps. The `lazy-lock.json` note was also missing.

```markdown
# dotfiles

tmux + neovim + WezTerm + Claude Code, wired for a keyboard-only,
per-project workflow.

## Setup (fresh machine)

\`\`\`bash
./install.sh                          # symlinks + bootstraps TPM and tmux plugins
./packages/install-packages.sh        # needs sudo, run interactively
./packages/install-tree-sitter-cli.sh # needed before neovim compiles parsers
./packages/install-neovim.sh
./packages/install-font.sh
\`\`\`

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

\`\`\`bash
bats tests/*.bats
(cd nvim && nvim --headless -u NONE -c "set rtp+=." -c "luafile tests/claude_bridge_spec.lua")
\`\`\`
```

- [ ] **Step 2: Manual end-to-end run against `aical`** *(run by you, interactively)*

1. `tmux-project aical` → no worktree, stay on current branch. Confirm: 3 panes, Claude starts in the left one, nvim opens in the top right already `cd`'d into `~/Projects/aical`, the bottom-right shell is there too.
2. Inside the Claude pane, run `/rename test-rename`. Confirm the tmux status bar's session name updates to `test-rename` without you touching tmux.
3. In the nvim pane, open a file, select a few lines, press `<leader>cs`. Switch to the Claude pane (`Ctrl+l`) and confirm the `@aical/...#Lx-y` reference is sitting in the prompt, unsent.
4. Exit that session (`tmux kill-session -t test-rename`). Run `tmux-project aical` again choosing "Rama nueva" + worktree "Sí" with a throwaway name. Confirm `~/Projects/aical/.claude/worktrees/<name>/` appears and nvim/terminal land there once it's ready.
5. Clean up the throwaway worktree: `git -C ~/Projects/aical worktree remove .claude/worktrees/<name>` (or let Claude's own exit-time cleanup handle it, per the worktrees doc).
6. Run `tmux-project aical` once more choosing "Rama existente" (pick any branch other than the current one) + worktree "No". Confirm it did a real `git checkout` in the main `aical` checkout — then check out back to your original branch when done.

- [ ] **Step 3: Commit**

```bash
cd ~/Projects/dotfiles
git add README.md
git commit -m "Add README and end-to-end verification checklist"
```
