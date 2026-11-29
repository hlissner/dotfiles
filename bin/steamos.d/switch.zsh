#!/usr/bin/env zsh
# Put my SteamOS boxes in Gaming Mode, or back in Desktop Mode, from here.
#
# SYNOPSIS:
#   hey .steamos switch (gaming|desktop) HOST...
#
# DESCRIPTION:
#   HOST is a Steam Deck or Steam Machine I can ssh into as deck (see
#   `hey .steamos sync`).
#
#   gaming is Steam's own "Return to Gaming Mode", desktop its "Switch to
#   Desktop", both by way of steamosctl. A HOST that's already where it's
#   told to go is left alone, so it's safe to repeat.
#
#   The session it leaves is ended, not asked: a game running in Gaming Mode,
#   or anything unsaved on the desktop, goes with it.
#
#   Desktop Mode is for this once, as it is from Steam's power menu. HOST
#   still boots into whichever mode it did before.
#
# ARGUMENTS:
#   1 MODE
#     gaming   -- Gaming Mode.
#     desktop  -- Desktop Mode.
#   * HOST @hosts

# Gaming Mode is gamescope's session, and this is the unit it runs as.
unit=gamescope-session.service

[[ ${1-} == (gaming|desktop) ]] || hey.abort "Expected gaming or desktop, not '${1-}'"
to=$1; shift
(( $# )) || hey.abort "No host given"

if [[ $to == gaming ]]; then
  mode="Gaming Mode"
  there="systemctl --user is-active -q $unit"
  switch="steamosctl switch-to-game-mode"
else
  mode="Desktop Mode"
  # KWin, under either of the names it goes by: gamescope having stopped
  # only means the old session is gone, not that the new one has come up.
  there="{ systemctl --user is-active -q plasma-kwin_wayland.service || systemctl --user is-active -q plasma-kwin_x11.service; }"
  switch="steamosctl switch-to-desktop-mode"
fi
# steamosctl returns as soon as it has asked, so it's on me to see it happen.
# The ssh session isn't the one being ended, and sits through it.
script="$there && exit 0
  $switch || exit 1
  for i in \$(seq 60); do sleep 1; $there && exit 0; done
  exit 1"

failed=0
for host; do
  hey.do ssh -o BatchMode=yes -o ConnectTimeout=5 -o User=deck $host $script </dev/null && continue
  hey.error "Couldn't put $host in $mode"
  failed=1
done
exit $failed
