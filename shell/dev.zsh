# >>> Shell productivity tools >>>
# Fuzzy file navigation and history
export FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS:---height=45% --layout=reverse --border=rounded --color=fg:#c5c9c5,bg:#181616,fg+:#c5c9c5,bg+:#282727,hl:#e6c384,hl+:#e6c384,info:#a292a3,prompt:#87a987,pointer:#87a987,border:#625e5a}"
export FZF_CTRL_T_COMMAND='fd --type f --hidden --exclude .git --exclude node_modules'
export FZF_CTRL_T_OPTS="--preview 'bat --color=always --style=numbers --line-range=:200 -- {}' --preview-window=right:55%:wrap --bind 'ctrl-/:change-preview-window(down|hidden|)'"
if (( $+commands[fzf] )); then
  source <(fzf --zsh)
fi

# Frequently visited directories: z <name>, zi
if (( $+commands[zoxide] )); then
  eval "$(zoxide init zsh)"
fi

# Explicit opt-in aliases; keep ls, cat, ll and la unchanged.
alias lg='lazygit'
alias el='eza --long --icons --git'
alias ela='eza --long --all --icons --git'
alias et='eza --tree --level=2 --icons'
# <<< Shell productivity tools <<<

if (( $+commands[starship] )); then
  eval "$(starship init zsh)"
fi
# Keep the user's default Neovim profile intact.
alias nvim-dev='NVIM_APPNAME=nvim-dev nvim'

# Project-scoped Neovim + Codex sessions; independent of the usual nvim alias.
source "${${(%):-%N}:A:h}/workspace.zsh"
