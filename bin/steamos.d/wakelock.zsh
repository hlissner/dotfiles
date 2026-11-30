#!/usr/bin/env zsh
# Keep my SteamOS boxes from dozing off, or let them again.
#
# SYNOPSIS:
#   hey .steamos wakelock (--on|--off) HOST...
#
# DESCRIPTION:
#   HOST is a Steam Deck or Steam Machine I can ssh into as deck (see
#   `hey .steamos sync`).
#
#   --on holds a systemd inhibitor against idling and sleeping, in a transient
#   unit of deck's. --off stops the unit, and the inhibitor goes with it.
#
#   Nothing is configured on HOST, so there's nothing to put back: a reboot
#   is as good as an --off. Safe to repeat either way.
#
# OPTIONS:
#   --on | --off
#     Stay awake, or go back to how it was. One of them is required.
#
# ARGUMENTS:
#   * HOST @hosts

unit=hey-wakelock

zparseopts -D -F -- -on=yes -off=no || exit 1
(( $#yes + $#no == 1 )) || hey.abort "Expected one of --on or --off"
on=$#yes
(( $# )) || hey.abort "No host given"

if (( on )); then
  verb="keep awake"
  # systemd-run is content once the unit has started, whether or not logind
  # then let it have its inhibitor. A unit that's still there a second on did.
  script="systemctl --user is-active -q $unit || {
    systemd-run --user --quiet --collect --unit=$unit \
      systemd-inhibit --what=idle:sleep --who=hey --why=wakelock sleep infinity &&
    sleep 1 && systemctl --user is-active -q $unit; }"
else
  verb="let go of"
  script="! systemctl --user is-active -q $unit || systemctl --user stop $unit"
fi

failed=0
for host; do
  hey.do ssh -o BatchMode=yes -o ConnectTimeout=5 -o User=deck $host $script </dev/null && continue
  hey.error "Couldn't $verb $host"
  failed=1
done
exit $failed
