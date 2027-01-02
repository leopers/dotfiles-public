#!/usr/bin/env python3
"""Create a local, versioned snapshot of the custom macOS development environment."""
import argparse
import datetime
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

HOME=Path.home()
CONFIG=Path(os.environ.get('XDG_CONFIG_HOME') or HOME/'.config')
DATA=Path(os.environ.get('XDG_DATA_HOME') or HOME/'.local/share')/'nvim-dev'
PROFILE=CONFIG/'nvim-dev'
MARKER='leo-dev-dotfiles-v1\n'
ENVIRONMENTS=('python-host','science-kernel','debugpy')
NVIM_FILES=(Path(__file__).resolve().parent/'config-manifest.txt').read_text().splitlines()
REPO_FILES=('README.md','Brewfile','restore-config.py','restore-runtimes.py','install.py','doctor.py',
            'LICENSE','shell/dev.zsh','shell/workspace.zsh','tests/test_install.py','tests/test_workspace.py','.github/workflows/ci.yml','scripts/check-repo.py','scripts/check-nvim.lua','examples/signal-lab/README.md','examples/signal-lab/.gitignore','examples/signal-lab/pyproject.toml','examples/signal-lab/src/experiment.py','examples/signal-lab/src/signal_demo.cpp','examples/signal-lab/docs/report.tex','.gitignore','config-manifest.txt')
# Explicit static, visually reviewed demo assets; never copy generated project state.
DEMO_ASSETS=('assets/screenshots/editor.png','assets/screenshots/action-menu.png',
             'assets/screenshots/build-run.png','assets/screenshots/diff-review.png',
             'assets/screenshots/signal-plot.png','assets/screenshots/report-preview.png')


def run(cmd, **kwargs):
    return subprocess.run([str(x) for x in cmd],check=True,text=True,**kwargs)


def text_file(src):
    if not src.is_file() or src.is_symlink(): raise SystemExit(f'Missing or symlinked configuration: {src}')
    value=src.read_text()
    if src.name=='config.ghostty':
        # The generated header may contain a private path; only normalize comment lines.
        value=''.join(line.replace(str(HOME)+'/','~/') if line.lstrip().startswith('#') else line
                      for line in value.splitlines(keepends=True))
    # Conservative guard against explicit secret assignments. The allowlist is the primary protection.
    if re.search(r'(?im)^\s*(?:export\s+)?(?:[A-Z0-9_]*(?:API[_-]?KEY|ACCESS[_-]?TOKEN|PASSWORD|SECRET)[A-Z0-9_]*)\s*=\s*[\"\']?[^\s\"\']+',value):
        raise SystemExit(f'Possible credential assignment in {src}; review before making a snapshot.')
    if re.search(r'(?m)(?:/Users/|/home/)[A-Za-z0-9._-]+(?:/|\b)', value):
        raise SystemExit(f'Personal absolute home path in {src}; review before making a snapshot.')
    return value


def inventory():
    result={f'config/nvim-dev/{name}':text_file(PROFILE/name) for name in NVIM_FILES}
    result['config/tmux/tmux.conf']=text_file(CONFIG/'tmux/tmux.conf')
    result['config/starship.toml']=text_file(CONFIG/'starship.toml')
    result['config/ghostty/config.ghostty']=text_file(HOME/'Library/Application Support/com.mitchellh.ghostty/config.ghostty')
    for name in ENVIRONMENTS:
        exe=DATA/name/'bin/python'
        if not exe.exists(): raise SystemExit(f'Missing installed runtime: {exe}')
        freeze=run(['uv','pip','freeze','--no-cache','--python',exe],capture_output=True).stdout
        lines=freeze.splitlines()
        if not lines or any(not re.fullmatch(r'[A-Za-z0-9_.-]+==[A-Za-z0-9_.+!\-]+',s) for s in lines): raise SystemExit(f'Unexpected non-index dependency in {name}; refusing to record paths or URLs.')
        result[f'requirements/{name}.txt']='\n'.join(sorted(lines,key=str.lower))+'\n'
    jar=DATA/'java-debug/com.microsoft.java.debug.plugin.jar'
    if not jar.is_file(): raise SystemExit('Java debug server bundle not found.')
    result['requirements/java-debug.sha256']=hashlib.sha256(jar.read_bytes()).hexdigest()+'\n'
    versions=[]
    for cmd in (['nvim','--version'],['tmux','-V'],['uv','--version'],['git','--version'],['java','-version'],[DATA/'python-host/bin/python','--version']):
        r=run(cmd,capture_output=True);versions.append((r.stdout or r.stderr).splitlines()[0])
    result['versions.txt']='\n'.join(versions)+'\n'
    # Reuse repository-maintained documentation and installers rather than
    # regenerating them from obsolete embedded templates.
    source=Path(__file__).resolve().parent
    for name in REPO_FILES:
        result[name]=text_file(source/name)
    for name in DEMO_ASSETS:
        asset=source/name
        if asset.is_symlink() or not asset.is_file(): raise SystemExit(f'Missing static demo asset: {name}')
        contents=asset.read_bytes()
        if not contents.startswith(b'\x89PNG\r\n\x1a\n'): raise SystemExit(f'Not a PNG: {name}')
        result[name]=contents
    result.update({'snapshot-dev-dotfiles.py':Path(__file__).read_text(),'.snapshot-format':MARKER})
    return result


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--check',action='store_true');p.add_argument('--refresh',action='store_true');p.add_argument('--repo',type=Path,default=Path(__file__).resolve().parent);a=p.parse_args()
    repo=a.repo.expanduser().absolute()
    if repo.is_symlink(): raise SystemExit('Refusing to use a symlink repository.')
    repo=repo.resolve()
    if repo.exists():
        if not a.refresh or not (repo/'.git').is_dir() or not (repo/'.snapshot-format').is_file() or (repo/'.snapshot-format').read_text()!=MARKER: raise SystemExit(f'{repo} already exists. No changes made; choose another path or use --refresh on this snapshot repo.')
        if run(['git','-C',repo,'status','--porcelain'],capture_output=True).stdout.strip(): raise SystemExit('Repository has uncommitted changes. Review/commit them before refreshing.')
    elif a.refresh: raise SystemExit('No snapshot repository found to refresh.')
    files=inventory()
    for name in ('restore-config.py','restore-runtimes.py','snapshot-dev-dotfiles.py'): compile(files[name],name,'exec')
    print(f'Validated {len(files)} allowlisted files; no runtime files or credentials copied.')
    if a.check: print('Dry run complete; nothing changed.');return
    if not repo.exists():
        repo.mkdir(parents=True,exist_ok=False)
        run(['git','-C',repo,'-c','init.defaultBranch=main','init'])
    for name,contents in files.items():
        path=repo/name
        if path.is_symlink() or any(parent.is_symlink() for parent in path.parents if parent!=HOME): raise SystemExit(f'Symlink detected: {path}')
        path.parent.mkdir(parents=True,exist_ok=True)
        if isinstance(contents,bytes): path.write_bytes(contents)
        else: path.write_text(contents)
    run(['git','-C',repo,'add','--',*files])
    if run(['git','-C',repo,'status','--porcelain'],capture_output=True).stdout.strip():
        if subprocess.run(['git','-C',str(repo),'commit','-m','Snapshot working development configuration'],check=False).returncode:
            print('Snapshot written and staged, but Git commit failed. Resolve Git identity/signing and commit manually.');return
    print('Local snapshot ready:',repo)
    run(['git','-C',repo,'log','-1','--oneline'])
    print('No remote or upload performed. Live configuration unchanged.')

if __name__=='__main__': main()
