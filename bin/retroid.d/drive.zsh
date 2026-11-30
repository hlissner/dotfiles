#!/usr/bin/env cached-nix-shell
#! nix-shell -i zsh -p scrcpy android-tools avahi
# Drive an Android device from this PC: its screen, my mouse, keyboard and clipboard.
#
# SYNOPSIS:
#   hey .retroid drive [HOST[:PORT]] [SCRCPY_ARGS...]
#   hey .retroid drive --reset HOST
#
# DESCRIPTION:
#   Connects to a device over adb and opens it in scrcpy. Click and type into
#   the window; Ctrl+V pastes this PC's clipboard, and whatever is copied on
#   the device lands in mine. Alt is scrcpy's own modifier: Alt+H home, Alt+B
#   back, Alt+S app switcher, Alt+O screen off, Alt+F fullscreen.
#
#   A HOST I can ssh into as root (my Retroids, once `hey .retroid sync`'s
#   sshd is up) needs nothing done on it: I put my adb key on it, have adbd
#   listen on the network for as long as the window is open, and put its USB
#   debugging switch back how I found it afterwards, and take my key back.
#   Nothing to pair, and so nothing to unpair.
#
#   Any other device needs Wireless debugging on (Settings > Developer
#   options), and the rest of this is about those.
#
#   Wireless debugging picks a new port every time it's switched on, so PORT
#   is best left out: the device announces it over mDNS and I take it from
#   there, asking only if nothing answers. With no HOST either, the one device
#   on the network announcing itself is the one I use.
#
#   A computer the device hasn't met has to be paired once. When the connection
#   is refused this asks for the code from "Pair device with pairing code" (and
#   that dialog's port, if mDNS doesn't volunteer it), pairs, and carries on.
#   That pairing and the Wireless debugging switch are the device's to undo:
#   adb can't forget a pairing from this end.
#
#   Anything after HOST goes to scrcpy as is: -S to turn the device's screen
#   off while driving it, -K for a real (HID) keyboard, -m 1280 if the wifi
#   can't keep up, --new-display for a second screen instead of a mirror.
#
# OPTIONS:
#   --reset
#     Open nothing; only undo what a run that was killed before it could clean
#     up left on HOST. Harmless where there's nothing to undo.
#
# ARGUMENTS:
#   1 HOST @hosts
#   * SCRCPY_ARG

function announced {  # connect|pairing [ADDR] -> ADDR:PORT...
  # nixpkgs builds adb without its mDNS half, so avahi does the asking. Where
  # its daemon isn't running this finds nobody, and I ask for ports instead.
  local -a found=( ${(f)"$(avahi-browse -rpt _adb-tls-$1._tcp 2>/dev/null \
    | awk -F';' '$1 == "=" && $3 == "IPv4" { print $8 ":" $9 }')"} )
  [[ ${2-} ]] && found=( ${(M)found:#$2:*} )
  print -rl -- ${(u)found}
}

# adb asks $HOME where to keep its keys and nobody else: no $ANDROID_USER_HOME,
# no XDG. So it gets a home of its own, where .android is the home itself.
# scrcpy too: adb's clients mkdir ~/.android as readily as its daemon.
android=${XDG_DATA_HOME:-$HOME/.local/share}/android
[[ -e $android/.android ]] || { mkdir -p $android && ln -sfn . $android/.android } \
  || hey.abort "Couldn't give adb a home in $android"
function adb { HOME=$android command adb "$@" }

function reachable { [[ $(adb -s $serial get-state 2>&1) == device ]] }

host= port= reset=
[[ ${1-} == --reset ]] && { reset=1; shift }
[[ ${1-} == [^-]* ]] && { host=$1; shift }
[[ $host == *:* ]] && port=${host##*:} host=${host%:*}

# cached-nix-shell replays the environment of the nix-shell it cached, $TMPDIR
# included, which was deleted when that shell exited. adb's daemon logs there
# and dies when it can't.
[[ -d ${TMPDIR-} ]] || export TMPDIR=/tmp
adb start-server 2>/dev/null || hey.abort "Couldn't start adb's daemon"

# mDNS deals in addresses, so a name has to become one to be found in it.
addr=$host
[[ $host ]] && addr=${${(f)"$(getent ahostsv4 $host)"}[1]%% *}
addr=${addr:-$host}

function root {  # COMMAND
  ssh -o BatchMode=yes -o ConnectTimeout=5 -o User=root $host "$@" </dev/null
}

function cleanup {
  [[ $serial ]] && adb disconnect $serial &>/dev/null
  # adb's daemon outlives everything that ever asked for it. It goes with the
  # last device, so a second drive (or a cable) doesn't lose it under itself.
  [[ $(adb devices 2>/dev/null) == *$'\t'* ]] || adb kill-server &>/dev/null
  [[ $was ]] || return 0
  # Left set, adbd would listen on the network whenever USB debugging is on.
  # And cat, not mv: the file keeps the owner adbd expects that way.
  # The -e, for --reset on a device I never left a key on: a file made here
  # would be root's, and the system couldn't add a key to it after.
  hey.do root "f=/data/misc/adb/adb_keys
    if [ -e \$f ]; then grep -vF '$mine' \$f >\$f.hey; cat \$f.hey >\$f; rm -f \$f.hey; fi
    setprop service.adb.tcp.port '' && settings put global adb_enabled $was && rm -f $state &&
      if [ $was = 1 ]; then setprop ctl.restart adbd; fi" && return
  hey.warn "Couldn't clean up after myself on $host: adbd may still be listening" \
    "on port 5555, and trusting this computer. \`hey .retroid drive --reset $host\` once it's back."
  return 1
}

# zsh runs the EXIT trap when ^C or a hangup kills it, but not for a plain
# kill. And without traps_async it would sit on the signal until scrcpy quit.
setopt traps_async
trap cleanup EXIT
trap 'exit 143' TERM

# The id, because a Termux sshd lets anyone in as "root" and means none of it.
# Where the device remembers how I found its USB debugging switch, so a run
# that never got to clean up doesn't teach the next one that "on" is normal.
state=/data/local/tmp/hey-adbdrive
serial= was=
if [[ $host && ! $port && $(root 'id -u' 2>/dev/null) == 0 ]]; then
  # The key Wireless debugging's pairing would have put there, and the port
  # `adb tcpip` would have set, without a cable or a dialog between us.
  key=$(<$android/adbkey.pub) || hey.abort "adb has no key of its own yet?"
  # adbd reads no further than the key, so the comment is mine to sign: what
  # cleanup removes is a line I wrote, be it this run or one that was killed,
  # and never a key that got there some other way.
  mine="${key%% *} hey-adbdrive"
  was=$(root "cat $state 2>/dev/null || settings get global adb_enabled")
  [[ $was == 1 ]] || was=0
  serial=$host:5555
  [[ $reset ]] && { trap - EXIT; cleanup; exit }
  hey.do root "f=/data/misc/adb/adb_keys
    [ -e $state ] || echo $was >$state
    grep -qsF '${key%% *}' \$f || {
      echo '$mine' >>\$f; chown system:shell \$f; chmod 640 \$f; }
    setprop service.adb.tcp.port 5555
    if [ $was = 1 ]; then setprop ctl.restart adbd; else settings put global adb_enabled 1; fi
    for i in 1 2 3 4 5 6 7 8 9 10; do
      sleep 1; [ \"\$(getprop init.svc.adbd)\" = running ] && exit 0
    done; exit 1" || hey.abort "adbd wouldn't start on $host"
elif [[ $reset ]]; then
  hey.abort "--reset wants a HOST (and no port) that I can ssh into as root"
elif [[ $port ]]; then
  serial=$addr:$port
else
  [[ $host ]] && hey.warn "Can't ssh into $host as root, so it's Wireless debugging or nothing."
  local -a devices=( $(announced connect $addr) )
  if (( $#devices == 1 )); then
    serial=$devices[1]
  elif (( $#devices > 1 )); then
    hey.abort "More than one device is announcing itself; name one: ${(j:, :)devices%:*}"
  elif [[ ! $host ]]; then
    hey.abort "No device is announcing itself. Is Wireless debugging on? Failing that, pass HOST[:PORT]."
  else
    hey.warn "$host isn't announcing itself over mDNS."
    hey.ask port "Port, under \"IP address & Port\" in Wireless debugging (empty for 5555)"
    serial=$addr:${port:-5555}
  fi
fi

# Nothing to connect to in a dry run: adbd was never told to listen.
if [[ ! ( ${HEYDRYRUN:-} && $was ) ]]; then
  # adbd says running a moment before it listens.
  adb connect $serial >/dev/null
  [[ $was ]] && ! reachable && sleep 2 && adb connect $serial >/dev/null
  if ! reachable; then
    # Wireless debugging only talks to computers it has been paired with, once
    # each, over a second port that exists while its dialog is open.
    hey.warn "Can't reach adb on $serial. This computer may not be paired yet:" \
      "tap \"Pair device with pairing code\" in Wireless debugging and leave it open."
    pair_code= pair=
    hey.ask pair_code "Pairing code (empty to give up)"
    if [[ $pair_code ]]; then
      pair=${"$(announced pairing ${serial%:*})"%%$'\n'*}
      if [[ ! $pair ]]; then
        pair_port=
        hey.ask pair_port "Pairing port, from that dialog"
        pair=${pair_port:+${serial%:*}:$pair_port}
      fi
      [[ $pair ]] && hey.do adb pair $pair $pair_code && adb connect $serial >/dev/null
    fi
  fi
  reachable || hey.abort \
    "Can't reach adb on $serial. Check the port against what Wireless debugging" \
    "shows, and if it's asking whether to trust this computer, say yes."
fi

title=$(adb -s $serial shell getprop ro.product.model </dev/null 2>/dev/null)
hey.do env HOME=$android scrcpy -s $serial --window-title "${title:-${host:-$serial}}" "$@"
