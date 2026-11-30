#!/usr/bin/env janet
# List the PC games in GameNative on HOST.
#
# SYNOPSIS:
#   hey .retroid ls HOST [-n]
#
# DESCRIPTION:
#   Use this to look up games before you `hey .retroid {pull,rm}` them. Lists
#   the game folders in GameNative/CustomGames on HOST's SD card, one per row:
#   name, whether anything is waiting in its Download/GameNative/GAME/ mailbox
#   (mbx), and the first exe in it. What push can put there is `hey .steamos ls
#   romm`'s to list.
#
# OPTIONS:
#   -n, --names
#     Names only, one per line.
#
# ARGUMENTS:
#   1 HOST @ssh-host

(use hey)
(import hey/steamos)
(import hey/retroid)

(defmain [_ host &opts names? [-n --names]]
  (when (nil? host) (usage))
  (retroid/android! host)
  (steamos/print-rows
    (seq [g :in (retroid/games host)]
      {:name (g :name) :appid "-" :exe (g :exe) :pfx (g :mbx) :pfx-label "mbx" :art ""})
    names?))
