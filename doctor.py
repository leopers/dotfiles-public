#!/usr/bin/env python3
"""Read-only checks for the macOS development profile."""
import os
from pathlib import Path
import platform
import shutil
import subprocess

home=Path.home()
config=Path(os.environ.get('XDG_CONFIG_HOME') or home/'.config')/'nvim-dev'
data=Path(os.environ.get('XDG_DATA_HOME') or home/'.local/share')/'nvim-dev'
def check(label,ok):
    print(f'{"OK" if ok else "MISSING":7} {label}')
def main():
    check('macOS',platform.system()=='Darwin')
    for exe in ('nvim','git','uv','tmux','fzf','clang','cmake','pyright-langserver','ruff','jdtls','texlab','latexmk','magick','codex'):
        check(exe+' on PATH',shutil.which(exe) is not None)
    if shutil.which('nvim'):
        print(subprocess.run(['nvim','--version'],capture_output=True,text=True).stdout.splitlines()[0])
    check('isolated Neovim configuration',(config/'init.lua').is_file())
    for name in ('python-host','science-kernel','debugpy'):
        check(name+' runtime',os.access(data/name/'bin/python',os.X_OK))
    check('science Jupyter kernel',(data/'python-host/share/jupyter/kernels/nvim-dev-science/kernel.json').is_file())
    check('Java debug adapter',(data/'java-debug/com.microsoft.java.debug.plugin.jar').is_file())
    print('Missing optional tools disable their associated workflows; no changes made.')
if __name__=='__main__':main()
