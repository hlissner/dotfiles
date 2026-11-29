#!/usr/bin/env zsh
# Keep my Retroid Pockets from suspending, or let them again.
#
# SYNOPSIS:
#   hey .retroid caffeine (1|0) HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .retroid sync`).
#
#   1 holds a kernel wake lock: the screen still times out, or goes dark when
#   I tell it to, but the device behind it stays up, and so does whatever I'm
#   doing to it over ssh. 0 lets go of the lock.
#
#   `hey .retroid sync`'s watcher looks for the lock too, and leaves airplane
#   mode alone for as long as it's held.
#
#   Nothing is configured on HOST, so there's nothing to put back: a reboot
#   is as good as a 0. Safe to repeat either way.
#
# ARGUMENTS:
#   1 STATE
#     1  -- Stay awake.
#     0  -- Back to how it was.
#   * HOST @hosts

lock=hey-caffeine  # lib/sshd.zsh's napper knows it by name

[[ ${1-} == [01] ]] || hey.abort "Expected 1 or 0, not '${1-}'"
on=$1; shift
(( $# )) || hey.abort "No host given"

if (( on )); then
  verb=caffeinate
  script="echo $lock >/sys/power/wake_lock"
else
  verb=decaffeinate
  # Unlocking a lock nobody holds is an error, and not one I care about.
  script="echo $lock >/sys/power/wake_unlock 2>/dev/null || :"
fi

failed=0
for host; do
  hey.do ssh -o BatchMode=yes -o ConnectTimeout=5 -o User=root $host $script </dev/null && continue
  hey.error "Couldn't $verb $host"
  failed=1
done
exit $failed
