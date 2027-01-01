#!/usr/bin/env python3
"""Preview or install the macOS development environment without touching .zshrc."""
import argparse
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys

ROOT=Path(__file__).resolve().parent

def run(*args):
    subprocess.run([str(x) for x in args],cwd=ROOT,check=True)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--apply',action='store_true',help='write configuration; otherwise preview')
    p.add_argument('--replace',action='store_true',help='replace differing configs with backups')
    p.add_argument('--editor-only',action='store_true',help='skip Ghostty, tmux and Starship configuration')
    p.add_argument('--dependencies',action='store_true',help='install Homebrew bundle (requires Homebrew)')
    p.add_argument('--runtimes',action='store_true',help='create missing Python runtimes and Java debug adapter')
    a=p.parse_args()
    if platform.system()!='Darwin':
        p.error('This profile targets macOS. Other operating systems are not supported.')
    if a.dependencies:
        if a.apply:
            if not shutil.which('brew'):p.error('Install Homebrew first.')
            run('brew','bundle','--file',ROOT/'Brewfile')
        else:print('Would install the Homebrew dependency bundle.')
    options=[flag for flag,on in [('--apply',a.apply),('--replace',a.replace),('--editor-only',a.editor_only)] if on]
    run(sys.executable,ROOT/'restore-config.py',*options)
    if a.runtimes:
        run(sys.executable,ROOT/'restore-runtimes.py',*(['--apply'] if a.apply else []))
    print('Launch: NVIM_APPNAME=nvim-dev nvim')
    if a.apply:
        print('Run :Lazy restore and :UpdateRemotePlugins in Neovim, then restart.')
    print('Optional shell setup: source shell/dev.zsh from your own .zshrc (use an absolute path).')

if __name__=='__main__':main()
