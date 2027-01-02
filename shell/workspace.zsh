# Optional project workspace launcher for Zsh. No global terminal settings.
function dev() {
  emulate -L zsh
  if (( $# > 1 )); then
    print -u2 'Usage: dev [project-directory]'
    return 2
  fi
  local root git_root name slug digest session editor ai pane ai_pane
  root=$(cd -P -- "${1:-.}" && pwd -P) || return 1
  if [[ -z "$root" || "$root" == *$'\n'* || "$root" == *$'\t'* ]]; then
    print -u2 'dev: unsupported project path'
    return 1
  fi
  # Opening a subdirectory of a Git project resumes the same workspace.
  if (( $+commands[git] )); then
    git_root=$(command git -C "$root" rev-parse --show-toplevel 2>/dev/null) || git_root=''
    if [[ -n "$git_root" ]]; then
      root=$(cd -P -- "$git_root" && pwd -P) || return 1
    fi
  fi
  if [[ "$root" == *$'\n'* || "$root" == *$'\t'* ]]; then
    print -u2 'dev: unsupported project path'
    return 1
  fi
  if ! (( $+commands[tmux] && $+commands[shasum] )); then
    print -u2 'dev: tmux and shasum are required'
    return 1
  fi
  # Canonical paths and a digest distinguish projects with the same basename.
  name=${root:t}
  slug=$(printf '%s' "$name" | LC_ALL=C tr -c 'a-zA-Z0-9_-' '-')
  digest=$(printf '%s' "$root" | command shasum -a 256) || return 1
  digest=${digest%% *}
  session="dev-${slug[1,32]:-project}-${digest[1,12]}"

  # Exact session matching prevents accidentally reusing another project.
  if ! command tmux has-session -t "=$session" 2>/dev/null; then
    editor=$(whence -p nvim) || { print -u2 'dev: nvim not found'; return 1; }
    ai=$(whence -p codex) || { print -u2 'dev: codex not found'; return 1; }
    # Pass program arguments separately (no interpolation into a shell command).
    pane=$(command tmux new-session -d -s "$session" -n workspace -x 160 -y 48 \
      -c "$root" -P -F '#{pane_id}' env NVIM_APPNAME=nvim-dev "$editor" .)
    if [[ "$pane" == %<-> ]]; then
      ai_pane=$(command tmux split-window -d -h -l '40%' -t "$pane" -c "$root" \
        -P -F '#{pane_id}' env "$ai")
      if [[ "$ai_pane" == %<-> ]]; then
        # Match the tag understood by Neovim's AI: Open or focus Codex action.
        command tmux set-option -p -t "$ai_pane" @nvim_dev_codex_root "$root" ||
          print -u2 'dev: Codex opened but could not be tagged'
      else
        print -u2 'dev: Codex pane could not be opened; use the Neovim AI action'
      fi
    elif ! command tmux has-session -t "=$session" 2>/dev/null; then
      print -u2 'dev: could not start project session'
      return 1
    fi
  fi

  # Do not nest tmux clients and do not rearrange an existing workspace.
  if [[ -n "${TMUX:-}" ]]; then
    command tmux switch-client -t "=$session"
  else
    command tmux attach-session -t "=$session"
  fi
}
