# Dotfiles — a macOS engineering workstation

A focused, keyboard-friendly development environment built around Ghostty, Zsh, tmux and Neovim. Designed for everyday software engineering, scientific computing, and technical writing, with an IDE-style command palette and a terminal-based AI workflow.

**Platform:** macOS on Apple Silicon or Intel. The original working installation was on Apple Silicon; Intel discovery is included but has not been tested end-to-end. Linux and Windows are not officially supported.

## What you get

| Area | Features |
| --- | --- |
| Editor | Kanagawa, project explorer, searchable actions, macOS editing shortcuts, Git diffs |
| Python | Pyright, Ruff, per-project interpreter selection, uv package actions, debugging |
| C/C++ | Clangd, compiler selection, standards, CMake profiles, sanitizers, Build & Run |
| Java | JDT LS, Maven/Gradle tasks, debug adapter |
| Science | Jupyter kernels, interactive cells, plots, NumPy/pandas variable previews, Python notebooks |
| LaTeX | VimTeX, TexLab, latexmk, build directory, Skim PDF preview |
| AI | Existing Codex split action inside tmux; authentication remains separate |

## Quick start

Requirements: macOS, Xcode Command Line Tools, Python 3 (3.10+ recommended), Homebrew on PATH. The tested Neovim version is recorded in `versions.txt`; Neovim 0.11-compatible plugin commits are recorded in `config/nvim-dev/lazy-lock.json`. Newer releases may require adjustments.

Clone this repository and enter its checkout directory. All commands below run from the checkout.

```sh
python3 install.py
```

This **only previews** configuration changes. To install the complete environment:

```sh
python3 install.py --apply --dependencies --runtimes
```

Homebrew may prompt for installation approval. The optional runtime step downloads pinned Python packages and a Java debug bundle; Python 3.12 is selected through uv. No personal shell or application preferences are overwritten automatically. If an existing configuration differs, the installer refuses to make partial changes unless you explicitly add `--replace`, in which case backups are created next to them.

To install just the isolated editor configuration, without installing terminal configs:

```sh
python3 install.py --apply --editor-only
```

For an existing installation, use `python3 install.py --apply --replace` only after reviewing the dry run. Existing Python runtimes are verified, not upgraded in place. Move incompatible environments aside before rebuilding them.

### First launch

```sh
NVIM_APPNAME=nvim-dev nvim
```

Run `:Lazy restore` to restore locked plugin commits, then `:UpdateRemotePlugins`. Restart Neovim. For Java, install a compatible JDK (the original setup uses Temurin 25) and set `JAVA_HOME` if you want to select a specific JDK. Codex CLI installation and login are optional and separate. Install or configure Skim for PDF auto-reload and use Ghostty for terminal image rendering.

The optional Zsh integration is in `shell/dev.zsh`; source it from your own `.zshrc` using the checkout's absolute path. It provides the `nvim-dev` alias without changing your default Neovim profile.

Run `python3 doctor.py` for a read-only dependency check.

## Everyday workflow

Open a project directory with `nvim-dev .` (or launch using the environment variable above). Press **Space Space** to search the command palette rather than memorizing shortcuts.

| Action | Key |
| --- | --- |
| Command palette | Space Space |
| Python interpreter selection | Space v p |
| C/C++ Build & Run | Space n g |
| Interactive run cell | Space i r |
| Variable explorer | Space i v |
| New Python notebook | Space i n |
| Save executed notebook outputs | Space i e |

Use the **Interactive: Start science kernel** action for the bundled scientific Python environment. For project environments, install ipykernel in the selected interpreter, register it, then start the project kernel.

Python notebooks open as code with cell delimiters and commented Markdown. Saving preserves unchanged cell metadata and outputs; changed code clears stale outputs. Export successful executed cells explicitly using the command palette. This is a text-based notebook editor, not a fully graphical JupyterLab replacement.

## Repository layout

```
config/nvim-dev/     Isolated Neovim profile and plugin lock
config-manifest.txt  Explicit list of editor files to restore/snapshot
config/ghostty/      Appearance and macOS shortcuts
config/tmux/         Panes, clipboard and status line
config/starship.toml Shell prompt
shell/dev.zsh        Optional shell integration
requirements/       Frozen Python runtimes and Java bundle SHA-256
Brewfile            Homebrew dependency inventory (not a lockfile)
install.py          Preview/install orchestrator
doctor.py           Read-only environment checks
restore-config.py   Backup-aware configuration copies
restore-runtimes.py Verified runtime installation
snapshot-dev-dotfiles.py  Allowlisted local snapshot
tests/              Offline safety checks
```

## Maintenance and privacy

Project-specific interpreter paths, compiler choices, targets, caches, virtual environments, kernel state, notebooks, AI transcripts and credentials are not tracked. The snapshot script uses an explicit allowlist. It requires a clean working tree, copies only configuration and pinned dependency inventories, and makes a local commit; it never pushes. The static shell files, documentation and installers are maintained in this repo rather than copied from personal startup files.

```sh
python3 snapshot-dev-dotfiles.py --refresh --repo . --check
python3 snapshot-dev-dotfiles.py --refresh --repo .
```

Review the changes before publishing. The refresh is intended for a machine with this full profile installed. See `versions.txt` for the tested toolchain; Homebrew dependencies are not version-pinned. Restore scripts do not install plugins or modify macOS application settings automatically.

Run the offline checks with `python3 -m unittest discover -s tests -v`.

## License

MIT for the repository's original configuration and scripts. External tools, plugins and dependencies retain their respective licenses; they are referenced, not bundled.
