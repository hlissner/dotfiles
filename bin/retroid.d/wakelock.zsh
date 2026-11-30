#!/usr/bin/env zsh
# Keep my Retroid Pockets from suspending, or let them again.
#
# SYNOPSIS:
#   hey .retroid wakelock (--on|--off) HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .retroid sync`).
#
#   --on holds a kernel wake lock: the screen still times out, or goes dark when
#   I tell it to, but the device behind it stays up, and so does whatever I'm
#   doing to it over ssh. --off lets go of the lock.
#
#   `hey .retroid sync`'s watcher looks for the lock too, and leaves airplane
#   mode alone for as long as it's held.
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

lock=hey-wakelock  # lib/sshd.zsh's napper knows it by name

zparseopts -D -F -- -on=yes -off=no || exit 1
(( $#yes + $#no == 1 )) || hey.abort "Expected one of --on or --off"
on=$#yes
(( $# )) || hey.abort "No host given"

if (( on )); then
  verb="keep awake"
  script="echo $lock >/sys/power/wake_lock"
else
  verb="let go of"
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
