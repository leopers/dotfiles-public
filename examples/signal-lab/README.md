# SignalLab

A small synthetic experiment demonstrating the editor's scientific and native-code workflows. It contains no personal project files or data.

## Prepare a standalone copy

From the dotfiles checkout, choose a new local directory (outside the dotfiles Git root):

```sh
mkdir -p ~/Developer
test ! -e ~/Developer/signal-lab-demo && cp -R examples/signal-lab ~/Developer/signal-lab-demo
cd ~/Developer/signal-lab-demo
```

Initialize Git locally if you want to test diff review. Do not copy personal credentials into the example.

## Python and interactive cells

From this directory, open `dev .` (or `NVIM_APPNAME=nvim-dev nvim .`). Open `src/experiment.py` and use the command palette to start the science kernel and run the `# %%` cells. The final cell draws a plot and writes it into `build/`.

Alternatively: `uv run python src/experiment.py`.

## C++

Open `src/signal_demo.cpp`, then use **C/C++: Build & Run** from the command palette. The output shows the RMS amplitude of a unit sinusoid (approximately 0.707107).

## LaTeX

Open `docs/report.tex`, then use **LaTeX: Toggle continuous compilation** followed by **LaTeX: Open PDF preview**. VimTeX/latexmk and Skim are required for live preview. The report is standalone; the numerical values refer to the deterministic Python example.

## AI and review

Use the Codex pane to explain the code, propose a small testable change, and run tests or the demo. Use **Git: Review all uncommitted changes** to inspect modifications. Work on a copy or a branch if you want to preserve the example.
