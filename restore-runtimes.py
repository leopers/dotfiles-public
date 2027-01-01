#!/usr/bin/env python3
"""Create missing pinned Python runtimes and verify the Java debug adapter."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile

ROOT=Path(__file__).resolve().parent
DATA=Path(os.environ.get('XDG_DATA_HOME') or Path.home()/'.local/share')/'nvim-dev'
NAMES=('python-host','science-kernel','debugpy')
JAR=DATA/'java-debug/com.microsoft.java.debug.plugin.jar'
URL='https://open-vsx.org/api/vscjava/vscode-java-debug/0.59.0/file/vscjava.vscode-java-debug-0.59.0.vsix'

def run(*args,**kwargs):
    return subprocess.run([str(x) for x in args],check=True,**kwargs)

def pins(path):
    return {line.strip().lower() for line in path.read_text().splitlines() if line.strip()}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--apply',action='store_true')
    a=p.parse_args()
    for name in NAMES:
        print(('Check existing: ' if (DATA/name).exists() else 'Create: ')+name)
    print('Register or verify the science kernel; verify or fetch the Java debug bundle.')
    if not a.apply:
        print('Dry run. Add --apply to make changes.');return
    if not shutil.which('uv'):p.error('Install uv first.')
    DATA.mkdir(parents=True,exist_ok=True)
    for name in NAMES:
        venv=DATA/name;exe=venv/'bin/python';req=ROOT/'requirements'/f'{name}.txt'
        if venv.is_symlink():raise SystemExit(f'Refusing symlink environment: {name}')
        if venv.exists():
            if not exe.is_file():raise SystemExit(f'Incomplete runtime: {name}. Move it aside before retrying.')
            frozen=run('uv','pip','freeze','--python',exe,capture_output=True,text=True).stdout
            if not pins(req).issubset({line.strip().lower() for line in frozen.splitlines()}):
                raise SystemExit(f'{name} differs from recorded requirements. Existing environment left untouched; move it aside to recreate.')
            continue
        try:
            run('uv','venv','--python','3.12',venv)
            run('uv','pip','install','--python',exe,'-r',req)
        except BaseException:
            if venv.is_dir() and not venv.is_symlink():shutil.rmtree(venv)
            raise
    kernel=DATA/'python-host/share/jupyter/kernels/nvim-dev-science/kernel.json'
    science=DATA/'science-kernel/bin/python'
    if kernel.exists():
        if json.loads(kernel.read_text())['argv'][0]!=str(science):
            raise SystemExit('Existing science kernel refers to another interpreter; review it before replacing.')
    else:
        run(science,'-m','ipykernel','install','--prefix',DATA/'python-host','--name','nvim-dev-science','--display-name','Python (Neovim Science)')
    expected=(ROOT/'requirements/java-debug.sha256').read_text().strip()
    if JAR.exists():
        if hashlib.sha256(JAR.read_bytes()).hexdigest()!=expected:raise SystemExit('Existing Java debug bundle differs; not replaced.')
    else:
        with tempfile.TemporaryDirectory() as tmp:
            archive=Path(tmp)/'debug.vsix';staged=Path(tmp)/'bundle.jar'
            run('curl','--fail','--location','--retry','2','--max-time','120','--output',archive,URL)
            with zipfile.ZipFile(archive) as z:
                matches=[n for n in z.namelist() if n.startswith('extension/server/com.microsoft.java.debug.plugin-') and n.endswith('.jar') and '/' not in n.removeprefix('extension/server/')]
                if len(matches)!=1:raise SystemExit('Unexpected Java debug archive contents.')
                with z.open(matches[0]) as src,staged.open('wb') as dst:shutil.copyfileobj(src,dst)
            if hashlib.sha256(staged.read_bytes()).hexdigest()!=expected:raise SystemExit('Java bundle checksum mismatch; not installed.')
            JAR.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(staged,JAR)
    print('Runtime dependencies ready. Start nvim-dev and run :Lazy restore and :UpdateRemotePlugins.')
if __name__=='__main__':main()
