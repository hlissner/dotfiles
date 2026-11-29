#!/usr/bin/env zsh
# Keep my SteamOS boxes from dozing off, or let them again.
#
# SYNOPSIS:
#   hey .steamos caffeine (1|0) HOST...
#
# DESCRIPTION:
#   HOST is a Steam Deck or Steam Machine I can ssh into as deck (see
#   `hey .steamos sync`).
#
#   1 holds a systemd inhibitor against idling and sleeping, in a transient
#   unit of deck's. 0 stops the unit, and the inhibitor goes with it.
#
#   Nothing is configured on HOST, so there's nothing to put back: a reboot
#   is as good as a 0. Safe to repeat either way.
#
# ARGUMENTS:
#   1 STATE
#     1  -- Stay awake.
#     0  -- Back to how it was.
#   * HOST @hosts

unit=hey-caffeine

[[ ${1-} == [01] ]] || hey.abort "Expected 1 or 0, not '${1-}'"
on=$1; shift
(( $# )) || hey.abort "No host given"

if (( on )); then
  verb=caffeinate
  # systemd-run is content once the unit has started, whether or not logind
  # then let it have its inhibitor. A unit that's still there a second on did.
  script="systemctl --user is-active -q $unit || {
    systemd-run --user --quiet --collect --unit=$unit \
      systemd-inhibit --what=idle:sleep --who=hey --why=caffeine sleep infinity &&
    sleep 1 && systemctl --user is-active -q $unit; }"
else
  verb=decaffeinate
  script="! systemctl --user is-active -q $unit || systemctl --user stop $unit"
fi

failed=0
for host; do
  hey.do ssh -o BatchMode=yes -o ConnectTimeout=5 -o User=deck $host $script </dev/null && continue
  hey.error "Couldn't $verb $host"
  failed=1
done
exit $failed
