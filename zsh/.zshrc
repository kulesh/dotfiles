path=(/opt/homebrew/bin /opt/homebrew/opt/ruby/bin $path)   # each once (typeset -U in .zshenv)
export EDITOR="vim"

export CLICOLOR=YES
export LSCOLORS="Gxfxcxdxbxegedabagacad"

# Treat # as a comment at the prompt too, so pasted commands with notes work
setopt interactive_comments

# history
setopt EXTENDED_HISTORY
# sharehistory writes each command as it runs and reads the other windows';
# zsh's manual says not to add inc_append_history_time to it.
setopt histignorealldups sharehistory
HISTSIZE=1024
SAVEHIST=1024
HISTFILE=~/.zsh_history

#auto complete
autoload -Uz compinit
compinit -u
zstyle ':completion:*' auto-description 'specify: %d'
zstyle ':completion:*' completer _expand _complete _correct _approximate
zstyle ':completion:*' format 'Completing %d'
zstyle ':completion:*' group-name ''
zstyle ':completion:*' list-colors ''
zstyle ':completion:*' list-prompt %SAt %p: Hit TAB for more, or the character to insert%s
zstyle ':completion:*' matcher-list '' 'm:{a-z}={A-Z}' 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=* l:|=*'
zstyle ':completion:*' menu select=long
zstyle ':completion:*' select-prompt %SScrolling active: current selection at %p%s
zstyle ':completion:*' use-compctl false
zstyle ':completion:*' verbose true
zstyle ':completion:*:*:kill:*:processes' list-colors '=(#b) #([0-9]#)*=0=01;31'
zstyle ':completion:*:kill:*' command 'ps -u $USER -o pid,%cpu,tty,cputime,cmd'


# Set up fzf key bindings and fuzzy completion
source <(fzf --zsh)
export FZF_DEFAULT_OPTS='--height 50% --reverse --border --inline-info'
export FZF_DEFAULT_COMMAND='fd --type f'
export FZF_COMPLETION_TRIGGER='~~'
export FZF_CTRL_T_OPTS="--preview '(highlight -O ansi -l {} 2> /dev/null || cat {} || tree -C {}) 2> /dev/null | head -200'"
export FZF_ALT_C_OPTS="--preview 'tree -C {} | head -200'"


eval "$(mise activate zsh)"
# Completion for mise, and so for the project aliases (workon, mkproject, ...),
# which zsh completes as the mise command they expand to.
source <(mise completion zsh)
eval "$(starship init zsh)"

# Project commands (mkproject, workon, ...) are mise tasks with shell aliases
# from ~/.config/mise/config.toml. These two parts have to live in the shell:
# following a command to a new directory, and the per-project sandbox.
source "$DOTFILES/lib/follow.zsh"
source "$DOTFILES/lib/sandbox.sh"
# When dsync or an edit changes the shell's config, reload before the next prompt.
source "$DOTFILES/lib/reload.zsh"

# Aliases
alias_if_exists() {
  command -v "$2" &> /dev/null && alias "$1"="$2"
}

# Alias only in interactive shell to avoid tripping Claude Code
if [[ -o interactive ]]; then
    eval "$(zoxide init zsh --cmd cd)"
    # Put this Mac's keys back in the agent after a reboot, so git can sign
    # without a prompt: the enclave keys through Apple's provider (ADR-015),
    # and a file key with its passphrase from the Keychain.
    if [[ $OSTYPE == darwin* ]]; then /usr/bin/ssh-add --apple-load-keychain -q 2>/dev/null; fi
    () {
        local agent handle
        agent=$(ssh-add -L 2>/dev/null)
        for handle in ~/.ssh/id_enclave_{auth,sign}(N); do
            [[ $agent == *"$(cut -d' ' -f2 "$handle.pub" 2>/dev/null)"* ]] ||
                SSH_SK_PROVIDER=/usr/lib/ssh-keychain.dylib ssh-add -q "$handle" 2>/dev/null
        done
    }
    alias_if_exists cat bat
    alias_if_exists top htop
    alias_if_exists grep rg
    alias_if_exists ls eza
    alias_if_exists time hyperfine
    alias_if_exists vim nvim

    # Say when this Mac's dotfiles differ from GitHub, as of the last fetch;
    # the fetch is refreshed in the background at most once a day.
    () {
        local -a fetched=($DOTFILES/.git/FETCH_HEAD(Nmh-24)) changed state
        (( $#fetched )) || (GIT_TERMINAL_PROMPT=0 git -C "$DOTFILES" fetch -q &>/dev/null &)
        local counts
        counts=$(git -C "$DOTFILES" rev-list --left-right --count '@{upstream}...HEAD' 2>/dev/null) || return 0
        changed=(${(f)"$(git -C "$DOTFILES" --no-optional-locks status --porcelain)"})   # no index lock while dsync may run
        local behind=${counts%%$'\t'*} ahead=${counts##*$'\t'}
        (( behind )) && state+=("$behind from other Macs")
        # A Mac that only receives (dsync found it can't push) has nothing to share.
        if [[ $(git -C "$DOTFILES" config --bool dotfiles.readonly) != true ]]; then
            (( ahead )) && state+=("$ahead to share")
            (( $#changed )) && state+=("$#changed changed here")
        fi
        if (( $#state )); then print "dotfiles: ${(j:, :)state}. Run dsync."; fi
    }

    function y() {
        local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
        command yazi "$@" --cwd-file="$tmp"
        IFS= read -r -d '' cwd < "$tmp"
        [ "$cwd" != "$PWD" ] && [ -d "$cwd" ] && builtin cd -- "$cwd"
        rm -f -- "$tmp"
    }
fi

