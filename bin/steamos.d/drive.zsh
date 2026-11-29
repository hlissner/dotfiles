#!/usr/bin/env cached-nix-shell
#! nix-shell -i zsh -p freerdp
# Drive a SteamOS box's desktop from this PC: its screen, my mouse, keyboard and clipboard.
#
# SYNOPSIS:
#   hey .steamos drive HOST [FREERDP_ARGS...]
#
# DESCRIPTION:
#   Starts KRDP (KDE's RDP server, which SteamOS ships) on HOST over ssh, and
#   opens it in FreeRDP. HOST has to be in Desktop Mode, which is the one
#   thing to do by hand, and to have been through `hey .steamos sync`, for my
#   ssh key and the certificate KRDP serves.
#
#   Nothing is left running, enabled or configured on HOST: the server lives
#   for as long as the window is open, behind a password made up for the
#   occasion, and is stopped when the window closes. While it's up it sits in
#   HOST's system tray, and can be quit from there as well.
#
#   Ctrl+V pastes this PC's clipboard and whatever is copied over there lands
#   in mine. Right Shift is FreeRDP's own modifier: RShift+Enter fullscreen,
#   RShift+G to let go of the keyboard, RShift+D to disconnect.
#
#   Anything after HOST goes to FreeRDP as is: /f for fullscreen, /size:WxH,
#   /sound to hear it.
#
# ARGUMENTS:
#   1 HOST @hosts
#   * FREERDP_ARG

unit=hey-krdp
cert=.local/share/krdpserver/krdp

function deck {  # COMMAND
  ssh -o BatchMode=yes -o ConnectTimeout=5 -o User=deck $host "$@" </dev/null
}

function cleanup {
  [[ $started ]] || return 0
  deck "systemctl --user stop $unit" && return
  hey.warn "Couldn't stop KRDP on $host: it may still be listening, on port 3389." \
    "Quit it from the system tray, or \`ssh $host systemctl --user stop $unit\`."
  return 1
}

host=${1-}
[[ $host == [^-/]* ]] || hey.abort "No host given"
shift

# cached-nix-shell replays the environment of the nix-shell it cached, $TMPDIR
# included, which was deleted when that shell exited. FreeRDP keeps the
# clipboard's files there.
[[ -d ${TMPDIR-} ]] || export TMPDIR=/tmp

deck true || hey.abort "Can't ssh into $host as deck. \`hey .steamos sync $host\` sees to that."
# KRDP wants KWin, and Game Mode's compositor is gamescope.
[[ $(deck 'systemctl --user show-environment') == *XDG_CURRENT_DESKTOP=KDE* ]] \
  || hey.abort "$host isn't in Desktop Mode (Steam > Power > Switch to Desktop)"
deck "test -s $cert.crt -a -s $cert.key" \
  || hey.abort "$host has no certificate for KRDP. \`hey .steamos sync $host\` makes one."

# zsh runs the EXIT trap when ^C or a hangup kills it, but not for a plain
# kill. And without traps_async it would sit on the signal until FreeRDP quit.
setopt traps_async
started=
trap cleanup EXIT
trap 'exit 143' TERM

# On its command line over there, so anyone on the Deck can read it for as
# long as it's worth anything. That's me, and it dies with the window.
pass=$(head -c 18 /dev/urandom | base64 | tr -d '/+=')
# --plasma: straight to KWin, where the portal would stop to ask whoever's
# holding the Deck for permission. A run that was killed may have left one up.
[[ ${HEYDRYRUN:-} ]] || started=1
[[ ${HEYDRYRUN:-} ]] || deck "systemctl --user stop $unit 2>/dev/null
  systemd-run --user --quiet --collect --unit=$unit krdpserver --plasma -u hey -p $pass \
    --certificate $cert.crt --certificate-key $cert.key || exit 1
  for i in 1 2 3 4 5 6 7 8 9 10; do
    ss -ltn | grep -q ':3389 ' && exit 0
    systemctl --user is-active -q $unit || break
    sleep 0.5
  done
  journalctl --user -u $unit -n 5 -o cat >&2; exit 1" || hey.abort "KRDP wouldn't start on $host"

# FreeRDP asks for 1024x768 unless told otherwise and KRDP obliges by scaling,
# so it's told: the screen's own size, pixel for pixel, in a window that
# can't be resized. A /size: of yours comes later and so wins.
size=$(deck 'export $(systemctl --user show-environment | grep ^WAYLAND_DISPLAY=)
  kscreen-doctor -j | jq -r "first(.outputs[] | select(.enabled)).size | \"\(.width)x\(.height)\""')
# Unless that's more than the monitor I'm at has room for (a Steam Machine on
# a 4K TV), in which case it's the largest size of the same shape that fits,
# with a little left over for niri's trimmings. KRDP does the shrinking, so
# the pixels I'd throw away never cross the network.
if [[ $size ]] && room=$(niri msg --json focused-output 2>/dev/null | jq -er '.logical | "\(.width) \(.height)"'); then
  w=${size%x*} h=${size#*x}
  (( fit = 900 * ${room% *} / w, fit > 900 * ${room#* } / h )) && (( fit = 900 * ${room#* } / h ))
  # Even, or the H.264 on the other end rounds it for me.
  (( fit < 1000 )) && size=$(( w * fit / 2000 * 2 ))x$(( h * fit / 2000 * 2 ))
fi

# tofu: the first certificate $host shows is the one it's held to after, which
# is why KRDP gets a lasting one rather than making its own up every time.
print -r -- $pass | hey.do sdl-freerdp /v:$host /u:hey /from-stdin:force /cert:tofu \
  /t:$host +clipboard /log-level:ERROR ${size:+/size:$size} "$@"
