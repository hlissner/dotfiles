#!/usr/bin/env zsh
# Keep my TrimUI Bricks from dozing off, or let them again.
#
# SYNOPSIS:
#   hey .brick wakelock (--on|--off) HOST...
#
# DESCRIPTION:
#   HOST is a running Brick I can ssh into as root (see `hey .brick sync`),
#   sitting at NextUI's main menu.
#
#   --on sets NextUI's screen timeout to Never, which is the one switch it has:
#   its suspend and its power-off both hang off the screen having gone dark on
#   its own first. --off puts back the timeout it had. Sleeping it by hand still
#   suspends it a minute later, wakelock or no.
#
#   Either way NextUI is restarted, there being no other way to make it read
#   its settings. Hence the main menu: a game or a tool would write its own
#   copy of them over mine as it quit.
#
#   Safe to repeat either way, and a reboot is as good as an --off: what undoes it
#   is a boot hook that removes itself.
#
# OPTIONS:
#   --on | --off
#     Stay awake, or go back to how it was. One of them is required.
#
# ARGUMENTS:
#   * HOST @hosts

settings=/mnt/SDCARD/.userdata/shared/minuisettings.txt
# The undo, and the sign that there's something to undo. .sync, or it would
# race the NextUI that's about to read what it writes.
hook=/mnt/SDCARD/.userdata/tg5040/.hooks/boot.d/wakelock.sync.sh

zparseopts -D -F -- -on=yes -off=no || exit 1
(( $#yes + $#no == 1 )) || hey.abort "Expected one of --on or --off"
on=$#yes
(( $# )) || hey.abort "No host given"

failed=0
for host; do
  hey.do ssh -o BatchMode=yes -o ConnectTimeout=5 -o User=root $host \
    "on=$on settings=$settings hook=$hook sh -s" <<'EOF'
pidof nextui.elf >/dev/null || exit 3
if [ $on = 1 ]; then
  [ -e $hook ] && exit 0
  was=$(sed -n 's/^screentimeout=//p' $settings)
  [ "$was" ] || exit 4
  # Never already, and by someone else's hand: not mine to undo later.
  [ $was = 0 ] && exit 0
  mkdir -p ${hook%/*}
  printf '#!/bin/sh\nsed -i "s/^screentimeout=.*/screentimeout=%s/" %s\nrm -f "$0"\n' \
    $was $settings >$hook
  chmod +x $hook
  sed -i 's/^screentimeout=.*/screentimeout=0/' $settings
else
  [ -e $hook ] || exit 0
  sh $hook
fi
sync
# It writes its settings back out on a clean exit. Shot dead it can't, and
# launch.sh's loop starts a fresh one that reads mine.
killall -9 nextui.elf
# One shot while asleep leaves these as frozen as it had them.
killall -CONT keymon.elf batmon.elf audiomon.elf 2>/dev/null
exit 0
EOF
  case $? in
    0) continue ;;
    3) hey.error "$host isn't at its main menu. Whatever's running would write its own" \
         "copy of NextUI's settings over mine when it quits; go back to the menu and re-run." ;;
    4) hey.error "$host has no screen timeout in $settings. Has NextUI booted yet?" ;;
    *) hey.error "Couldn't reach $host" ;;
  esac
  failed=1
done
exit $failed
