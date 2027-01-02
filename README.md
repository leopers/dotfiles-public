<div align="center">

# dotfiles

**A macOS development environment for engineering, research and AI-assisted coding.**

Ghostty · Neovim · tmux · Zsh

[![Configuration checks](https://github.com/leopers/dotfiles/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/leopers/dotfiles/actions/workflows/ci.yml)
![macOS](https://img.shields.io/badge/platform-macOS-555555)
![Neovim](https://img.shields.io/badge/Neovim-0.11.2-57A143?logo=neovim&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-blue)

[Features](#features) · [Showcase](#showcase) · [Installation](#installation) · [Workflow](#daily-workflow) · [Repository layout](#repository-layout)

</div>

![Neovim with a Python signal-processing project, syntax highlighting and the project explorer](assets/screenshots/editor.png)

A terminal-first workstation that brings IDE-style discovery, language tooling, debugging and scientific computing into a single environment, without requiring you to memorize dozens of keybindings. Built for software development and technical coursework, from Python experiments and native code to LaTeX reports.

## Features

| Workflow | Included |
| --- | --- |
| **Editor & navigation** | Kanagawa colors, project explorer, searchable command palette, macOS editing shortcuts, Git signs and diffs |
| **Python** | Pyright, Ruff, per-project interpreter selection, virtual environments, uv package actions, debugging |
| **C / C++** | Clangd, compiler and standard selection, CMake profiles, sanitizers, Build & Run |
| **Java** | JDT LS, Maven/Gradle tasks, debug adapter |
| **Scientific computing** | Jupyter kernels, interactive cells, plots, NumPy/pandas variable previews, Python notebooks |
| **LaTeX** | VimTeX, TexLab, latexmk, separate build directory, Skim PDF preview |
| **AI assistance** | Codex split action inside tmux; authentication remains separate |

## Showcase

### A discoverable editor

Open a project, start writing code and use the command palette to find actions by name. Press **Space** to discover groups of actions or **Space Space** to search the palette.

![Neovim's discoverable leader menu for Python environments, C/C++ toolchains, interactive computing, debugging, LaTeX and AI](assets/screenshots/action-menu.png)

### Build and run without leaving the editor

Compile and execute native code with an integrated output panel. This example calculates the RMS amplitude of a sampled sinusoid.

![C++ source and successful build-and-run output, showing 1000 samples and RMS amplitude 0.707107](assets/screenshots/build-run.png)

### AI-assisted change review

Use `dev .` to open Neovim and Codex in a project-specific tmux session. Inspect agent-generated modifications with **Git: Review all uncommitted changes** before accepting or committing them. The example below shows a real Diffview session reviewing a small synthetic Python change.

![Side-by-side Git diff with modified lines and file list](assets/screenshots/diff-review.png)

### Scientific computing & technical writing

Run Python cells with the science kernel, inspect NumPy arrays and plot experimental results. Compile LaTeX reports into a separate build directory and preview them in Skim.

<table>
<tr>
<td width="66%" valign="top">

<img src="assets/screenshots/signal-plot.png" alt="Moving-average filtering plot produced by the SignalLab Python demo" width="100%">

<p><strong>Scientific visualization</strong> — actual output of the seeded signal-processing experiment. SNR improves from <strong>11.06 dB to 22.94 dB</strong> in this example.</p>

</td>
<td width="34%" valign="top">

<img src="assets/screenshots/report-preview.png" alt="First page of a compiled LaTeX signal-processing report" width="100%">

<p><strong>Technical writing</strong> — actual compiled PDF from the included LaTeX example.</p>

</td>
</tr>
</table>

> **Try it yourself:** [SignalLab](examples/signal-lab) contains the Python, C++ and LaTeX examples. Copy it into a standalone working directory and follow its instructions.

The editor captures were rendered from real Neovim UI sessions using synthetic project files; window chrome is omitted. The plot and report are actual generated artifacts rather than screenshots of Jupyter or Skim.

## Installation

The environment targets macOS. The original working installation was on Apple Silicon; Intel discovery is included but has not been tested end-to-end. Linux and Windows are not officially supported.

### Prerequisites

- Xcode Command Line Tools
- Homebrew on PATH
- Python 3 (3.10+ recommended)
- Neovim 0.11.2 is the tested version; compatible plugin commits are recorded in [lazy-lock.json](config/nvim-dev/lazy-lock.json). Newer releases may require adjustments.

### 1. Clone and preview

```sh
git clone https://github.com/leopers/dotfiles.git
cd dotfiles
python3 install.py
```

The installer defaults to a **dry run**. Review the proposed changes before applying them.

### 2. Install

```sh
python3 install.py --apply --dependencies --runtimes
```

Homebrew may prompt for approval. The optional runtime step downloads pinned Python packages and a Java debug bundle; Python 3.12 is selected through uv.

For an isolated editor-only installation, without terminal configs:

```sh
python3 install.py --apply --editor-only
```

Existing differing configurations are not overwritten unless you explicitly add `--replace`, which creates backups. No personal shell or application preferences are overwritten automatically. Existing Python runtimes are verified, not upgraded in place; move incompatible environments aside before rebuilding them.

### 3. Launch Neovim

```sh
NVIM_APPNAME=nvim-dev nvim
```

Run `:Lazy restore` to restore locked plugin commits, then `:UpdateRemotePlugins`. Restart Neovim.

Source [shell/dev.zsh](shell/dev.zsh) from your own `.zshrc` using the checkout's absolute path if you want the optional `nvim-dev` alias without changing your default Neovim profile.

For an optional project-scoped tmux workspace, source [shell/workspace.zsh](shell/workspace.zsh) (already included when sourcing `shell/dev.zsh`), then run:

```sh
dev .
```

This launches Neovim and the installed Codex CLI in adjacent panes, or reattaches to the existing session for that project's canonical directory. Within a Git project, subdirectories resolve to the worktree root. Use the usual tmux detach sequence (Ctrl-b, then d) to leave the workspace running; sessions persist while the tmux server is running, not across a reboot. If the Codex pane is closed, use **AI: Open or focus Codex** in Neovim to reopen it.

For Java, install a compatible JDK (the original setup uses Temurin 25) and set `JAVA_HOME` if you want to select a specific JDK. Codex CLI installation and login are optional and separate. Install or configure Skim for PDF auto-reload and use Ghostty for terminal image rendering.

Run the read-only health check:

```sh
python3 doctor.py
```

## Daily workflow

Open the current project with `nvim-dev .` (or use `NVIM_APPNAME=nvim-dev nvim .` without the optional alias).

| Action | Key |
| --- | --- |
| Command palette | <kbd>Space</kbd> <kbd>Space</kbd> |
| Python interpreter selection | <kbd>Space</kbd> <kbd>v</kbd> <kbd>p</kbd> |
| C/C++ Build & Run | <kbd>Space</kbd> <kbd>n</kbd> <kbd>g</kbd> |
| Interactive run cell | <kbd>Space</kbd> <kbd>i</kbd> <kbd>r</kbd> |
| Variable explorer | <kbd>Space</kbd> <kbd>i</kbd> <kbd>v</kbd> |
| New Python notebook | <kbd>Space</kbd> <kbd>i</kbd> <kbd>n</kbd> |
| Save executed notebook outputs | <kbd>Space</kbd> <kbd>i</kbd> <kbd>e</kbd> |

### Scientific computing & notebooks

Use **Interactive: Start science kernel** for the bundled scientific Python environment. For project environments, install ipykernel in the selected interpreter, register it, then start the project kernel.

Python notebooks open as code with cell delimiters and commented Markdown. Saving preserves unchanged cell metadata and outputs; changed code clears stale outputs. Export successful executed cells explicitly using the command palette. This is a text-based notebook editor, not a fully graphical JupyterLab replacement.

### Technical writing & AI

VimTeX and latexmk support compiling reports into a separate build directory, with PDF preview in Skim. Use the AI actions to work with an installed and authenticated Codex CLI inside tmux, and inspect its changes using the editor's Git tooling. No API credentials are included.

## Repository layout

```text
config/
  nvim-dev/          Isolated Neovim profile and plugin lock
  ghostty/           Appearance and macOS shortcuts
  tmux/              Panes, clipboard and status line
  starship.toml      Shell prompt
shell/dev.zsh        Optional shell integration
shell/workspace.zsh  Project-scoped Neovim + Codex sessions
requirements/       Frozen Python runtimes and Java bundle SHA-256
Brewfile             Homebrew dependency inventory (not a lockfile)
config-manifest.txt  Allowlist of editor files
install.py           Preview/install orchestrator
doctor.py            Read-only environment checks
restore-config.py    Backup-aware configuration copies
restore-runtimes.py  Verified runtime installation
snapshot-dev-dotfiles.py  Allowlisted local snapshot
tests/               Offline safety checks
scripts/             Config validation and editor smoke test
.github/workflows/   GitHub Actions CI
examples/signal-lab/ Runnable demonstration
assets/screenshots/  Demo images
```

## Maintenance and privacy

Project-specific interpreter paths, compiler choices, targets, caches, virtual environments, kernel state, notebooks, AI transcripts and credentials are not tracked. The snapshot script uses an explicit allowlist. It requires a clean working tree, copies only configuration and pinned dependency inventories, and makes a local commit; it never pushes. The static shell files, documentation and installers are maintained here rather than copied from personal startup files.

```sh
python3 snapshot-dev-dotfiles.py --refresh --repo . --check
python3 snapshot-dev-dotfiles.py --refresh --repo .
```

Review changes before publishing. The refresh is intended for a machine with this full profile installed. See [versions.txt](versions.txt) for the tested toolchain; Homebrew dependencies are not version-pinned. Restore scripts do not install plugins or modify macOS application settings automatically.

CI runs the repository checks, offline tests and a pinned Neovim core smoke test on macOS. It does not install every language runtime or plugin; interactive features still require manual verification.

Run offline safety checks:

```sh
python3 scripts/check-repo.py
python3 -m unittest discover -s tests -v
```

## License

[MIT](LICENSE) for the repository's original configuration and scripts. External tools, plugins and dependencies retain their respective licenses; they are referenced, not bundled.
