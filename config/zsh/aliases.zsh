alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias -- -='cd -'

alias q=exit
alias clr=clear
alias sudo='sudo '
alias rm='rm -i'
alias mkdir='mkdir -pv'
alias wget='wget -c'
alias path='echo -e ${PATH//:/\\n}'
alias ports='netstat -tulanp'
alias mk=make
alias gurl='curl --compressed'

# An rsync that respects gitignore
alias rcp='lab rcp'

autoload -U zmv

function mkcd { mkdir "$1" && cd "$1"; }; compdef mkcd=mkdir

# notify CMD... -- notify me once the command completes.
function notify {
  local ret=$? t=$SECONDS
  (( $# )) && { "$@"; ret=$? }
  local type=info outcome=finished
  (( ret )) && type=error outcome="failed ($ret)"
  hey.notify -t 0 $type "${1:-Command} $outcome" \
    "${1:+$* — $(( (SECONDS - t) / 60 ))m$(( (SECONDS - t) % 60 ))s}"
  return $ret
}; compdef _precommand notify

function zman { PAGER="less -g -I -s '+/^       "$1"'" man zshall; }


# Systemd

alias jc='journalctl -xe'
alias jcu='journalctl -xe -u'
alias sc=systemctl
alias scu='systemctl --user'
alias scur='systemctl --user restart'
alias scus='systemctl --user status'
alias ssc='sudo systemctl'
alias sscr='sudo systemctl restart'
alias sscs='sudo systemctl status'
alias rctl='sudo resolvectl'
alias nctl='sudo networkctl'
alias bctl='bluetoothctl'

alias nonet='systemd-run --user --property=PrivateNetwork=yes --same-dir --pty'
alias noom='sudo systemd-run --uid=$USER --setenv=PATH="$PATH" --property=ManagedOOMPreference=omit --same-dir --pty --collect'
alias memcap=hey.memcap  # memcap 30G|50% CMD...
alias mountiso='sudo mount -o loop,ro -t udf'
alias pcp='rsync -a --info=progress2'
alias pmv='rsync -a --info=progress2 --remove-source-files'


# External programs

if (( $+commands[eza] )); then
  alias exa="eza --group-directories-first --git";
  alias l="eza -blF --icons";
  alias ll="eza -abghilmu";
  alias llm='ll --sort=modified'
  alias la="LC_COLLATE=C eza -ablF";
  alias tree='eza --tree'
else
  # BSD ls doesn't know --color or --group-directories-first, so ask once
  # instead of emitting four aliases that error on use.
  if ls --color=auto -d . >/dev/null 2>&1; then
    _ls='ls -F --color=auto --group-directories-first'
  else
    _ls='ls -FG'
  fi
  alias l="$_ls -lh"
  alias ll="$_ls -lhAi"
  alias llm='ll -t'
  alias la="LC_COLLATE=C $_ls -lhA"
  unset _ls
  # No `tree`: that's a real program, and it can speak for itself.
fi

if (( $+commands[nix] )); then
  alias ne=nix-env
  alias nf='nix flake'
  alias nfm='nix flake metadata'
  alias nfs='nix flake show'
  alias nr='nix repl'
  alias nrp='nix repl "<nixpkgs>"'
  alias ns='nix search'
  alias nsp='nix search nixpkgs'
fi
