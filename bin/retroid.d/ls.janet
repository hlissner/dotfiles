#!/usr/bin/env janet
# List the PC games in GameNative on HOST.
#
# SYNOPSIS:
#   hey .retroid ls HOST [-n]
#
# DESCRIPTION:
#   Use this to look up games before you `hey .retroid {pull,rm}` them. Lists
#   the game folders in GameNative/CustomGames on HOST's SD card, one per row:
#   name, whether it has a Wine container yet (pfx; it does once it's been
#   launched, and that's where its saves are), and the first exe in it. What
#   push can put there is `hey .steamos ls romm`'s to list.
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
  (retroid/root! host)
  (steamos/print-rows
    (seq [g :in (retroid/games host)]
      {:name (g :name) :appid "-" :exe (g :exe) :pfx (g :box) :art ""})
    names?))
