# Created by newuser for 5.9
# Lines configured by zsh-newuser-install
HISTFILE=~/.zsh_history
HISTSIZE=1000
SAVEHIST=1000
bindkey -e
# End of lines configured by zsh-newuser-install
# The following lines were added by compinstall
zstyle :compinstall filename '~/.zshrc'

autoload -Uz compinit
compinit
# End of lines added by compinstall

####################################################################################################
# Programming languages and runtimes

[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
[ -f "$HOME/.ghcup/env" ] && . "$HOME/.ghcup/env"
[ -f "$HOME/.deno/env" ] && . "$HOME/.deno/env"

####################################################################################################
# Alias definitions
if [ -f ~/.aliases ]; then
  . ~/.aliases
fi
if [ -f ~/.aliases.local ]; then
  . ~/.aliases.local
fi
alias sourcez='source ~/.zshrc'

# enable tools
eval "$(fnm env --use-on-cd --shell zsh)"
if command -v tailscale &>/dev/null; then
  eval "$(tailscale completion zsh)"
fi

eval "$(mise activate zsh)"
# enable tools - installed using mise
eval "$(direnv hook zsh)"
eval "$(fzf --zsh)"
eval "$(herdr completion zsh)"
eval "$(oh-my-posh init zsh --config ~/.config/oh-my-posh/negligible_edit.toml)"
eval "$(zoxide init zsh)"
# worktrunk
if command -v wt >/dev/null 2>&1; then eval "$(command wt config shell init zsh)"; fi

####################################################################################################
# Git commit signing goes through op-ssh-sign, which talks to the 1Password GUI
# app on the local display. Over ssh the approval dialog is unreachable and the
# commit just hangs, so drop signing for remote sessions.
# Use `GIT_CONFIG_COUNT=0 git commit -S` to sign anyway.
if [[ -n $SSH_CONNECTION ]]; then
  export GIT_CONFIG_COUNT=1
  export GIT_CONFIG_KEY_0=commit.gpgsign
  export GIT_CONFIG_VALUE_0=false
fi

# `gh auth status` makes a network call (~1s); `gh auth token` is a local
# keyring lookup (~30ms) and already yields nothing when not authenticated.
if command -v gh &>/dev/null; then
  GITHUB_TOKEN=$(gh auth token 2>/dev/null)
  if [[ -n $GITHUB_TOKEN ]]; then
    export GITHUB_TOKEN
    export MISE_GITHUB_TOKEN=$GITHUB_TOKEN
  else
    unset GITHUB_TOKEN
  fi
fi

if command -v nixos-rebuild &>/dev/null; then
  function nixos-up() { sudo nixos-rebuild switch --flake ~/dotfiles#${1:-$(hostname)}; }
fi
