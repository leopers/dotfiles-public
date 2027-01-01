#!/usr/bin/env python3
"""Restore configuration files with explicit confirmation and backups."""
import argparse
import datetime
import os
from pathlib import Path
import shutil

p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--apply',action='store_true',help='write files; default shows planned changes')
p.add_argument('--replace',action='store_true',help='allow replacement of differing files, with backups')
p.add_argument('--editor-only',action='store_true',help='only install the isolated Neovim profile')
a=p.parse_args()
repo=Path(__file__).resolve().parent
home=Path.home()
config=Path(os.environ.get('XDG_CONFIG_HOME') or home/'.config')
entries=(repo/'config-manifest.txt').read_text().splitlines()
if len(entries)!=len(set(entries)) or any(not item or Path(item).is_absolute() or '..' in Path(item).parts for item in entries):
    raise SystemExit('Invalid configuration manifest.')
mapping={**{repo/'config/nvim-dev'/item:config/'nvim-dev'/item for item in entries},
 repo/'config/tmux/tmux.conf':config/'tmux/tmux.conf',
 repo/'config/starship.toml':config/'starship.toml',
 repo/'config/ghostty/config.ghostty':home/'Library/Application Support/com.mitchellh.ghostty/config.ghostty'}
if a.editor_only:
    mapping={src:dst for src,dst in mapping.items() if src.is_relative_to(repo/'config/nvim-dev')}
plan=[]
conflicts=[]
for src,dst in mapping.items():
    if not src.is_file(): raise SystemExit(f'Missing source configuration: {src}')
    if src.is_symlink() or dst.is_symlink() or any(parent.is_symlink() for parent in dst.parents if parent!=home):
        raise SystemExit(f'Symlink detected, restore paused: {dst}')
    if dst.exists() and not dst.is_file(): raise SystemExit(f'Not a regular file: {dst}')
    if dst.is_file() and src.read_bytes()==dst.read_bytes(): continue
    if dst.exists() and not a.replace:
        print('CONFLICT existing differing file:',dst);conflicts.append(dst);continue
    plan.append((src,dst))
    print(('Replace with backup: ' if dst.exists() else 'Create: ')+str(dst))
if conflicts and a.apply:
    raise SystemExit('Existing differing files found. No changes made. Review the preview and add --replace to proceed.')
if not a.apply:
    print('Dry run. To write files, add --apply. To replace existing files, also add --replace.');raise SystemExit(0)
stamp=datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f')
for src,dst in plan:
    dst.parent.mkdir(parents=True,exist_ok=True)
    if dst.exists(): shutil.copy2(dst,dst.with_name(dst.name+'.pre-dotfiles-'+stamp))
    dst.write_bytes(src.read_bytes())
print('Configuration restored. Shell startup is intentionally not changed.')
