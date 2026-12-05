# dotfiles

neovim + WezTerm + Claude Code/Codex/Pi.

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
- `install.sh` **no** instala paquetes del sistema. Corré los pasos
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

### Paso 1 — Paquetes del sistema y toolchains

```bash
./packages/install-packages.sh
```

👤 En Linux pide contraseña de sudo. En macOS corre sin interacción.

Instala lo de uso diario (`rg`, `fd`, `fzf`, `bats`, `git`, `gh`, WezTerm) y
toolchains.

Verificar: el resumen final no debe decir `FALTA` en ninguna línea. Si alguna
falta, instalarla a mano antes de seguir.

### Paso 2 — PATH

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

### Paso 3 — neovim, tree-sitter y fuentes

```bash
./packages/install-tree-sitter-cli.sh   # antes de neovim: compila los parsers
./packages/install-neovim.sh
./packages/install-font.sh
```

Los tres detectan OS + arquitectura y bajan el binario correcto. En macOS
limpian el atributo de cuarentena, si no Gatekeeper mata el binario en el
primer uso.

Verificar: `nvim --version | head -1` y `tree-sitter --version`.

### Paso 4 — Symlinks de configuración

```bash
./install.sh
```

Linkea `nvim/` y `wezterm/`. Si un archivo real ya existe en el destino, lo
mueve a `.backup-<timestamp>` antes de linkear.

El script hace un preflight: corta si falta `git` o `curl`, y avisa (sin
cortar) si falta algún toolchain del paso 1.

### Paso 5 — Cuentas 👤

Estos pasos son por máquina y los tiene que hacer el humano — el agente no
puede autenticar en el navegador.

```bash
gh auth login
```

### Paso 6 — Plugins de neovim

```bash
nvim --headless "+Lazy! restore" +qa
```

`nvim/lazy-lock.json` está commiteado para que las versiones sean
reproducibles; `restore` sincroniza lo instalado con esos revisiones.

### Verificación final

```bash
bats tests/*.bats
```

---

## Tests

```bash
bats tests/*.bats
```

Los scripts de shell y los tests están escritos para **bash 3.2**, que es lo
que trae macOS en `/bin/bash`. Nada de `mapfile`, arrays asociativos ni
`readlink -f`.
