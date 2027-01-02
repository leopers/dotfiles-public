#!/usr/bin/env python3
"""Offline repository consistency and conservative publication checks."""
import ast
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / "config/nvim-dev"

def main():
    errors = []
    manifest = (ROOT / "config-manifest.txt").read_text().splitlines()
    actual = {str(p.relative_to(CONFIG)) for p in CONFIG.rglob("*") if p.is_file()}
    if len(set(manifest)) != len(manifest) or set(manifest) != actual:
        errors.append("config-manifest.txt does not match the editor configuration")
    lock = json.loads((CONFIG / "lazy-lock.json").read_text())
    if not lock or any(not re.fullmatch(r"[a-f0-9]{40}", x.get("commit", "")) for x in lock.values()):
        errors.append("Plugin lockfile contains a missing or invalid commit")

    tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).decode().split("\0")
    # Report only filenames, never potential secret contents.
    private_path = re.compile(r"(?:/Users/|/home/)[A-Za-z0-9._-]+(?:/|\b)")
    private_key = re.compile(r"-----BEGIN (?:[A-Z]+ )?PRIVATE KEY-----")
    secret = re.compile(r"\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})\b")
    for name in filter(None, tracked):
        path = ROOT / name
        if not path.is_file() or path.is_symlink():
            errors.append(f"Unexpected missing or symlinked file: {name}")
            continue
        if path.suffix in {".pem", ".key"} or path.name == ".env":
            errors.append(f"Potentially sensitive filename: {name}")
        # Demo images are reviewed visually before publication.
        if path.suffix.lower() in {".png", ".jpg", ".jpeg", ".webp"}:
            continue
        try:
            content = path.read_text()
        except UnicodeDecodeError:
            errors.append(f"Unexpected binary file: {name}")
            continue
        if private_path.search(content) or private_key.search(content) or secret.search(content):
            errors.append(f"Possible private path or credential in {name}")
        if path.suffix == ".py":
            try:
                ast.parse(content, filename=name)
            except SyntaxError:
                errors.append(f"Invalid Python syntax: {name}")
        if path.suffix == ".zsh":
            if subprocess.run(["zsh", "-n", str(path)], capture_output=True).returncode:
                errors.append(f"Invalid Zsh syntax: {name}")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print(f"Validated {len(actual)} configuration files, {len(lock)} plugin pins and tracked file hygiene.")
    return 0

if __name__ == "__main__":
    sys.exit(main())
