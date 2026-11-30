#!/usr/bin/env janet
# Remove a PC game from GameNative on HOST.
#
# SYNOPSIS:
#   hey .retroid rm HOST GAME... [--saves]
#
# DESCRIPTION:
#   Deletes GAME's folder from GameNative/CustomGames on HOST's SD card (`hey
#   .retroid ls HOST` knows the names). DOES NOT TOUCH SAVES ON ROMM.
#
#   --saves deletes the game's Wine container too, and its saves with it.
#
#   A GAME that's already gone, all but its saves (an rm without --saves),
#   still answers to its name with --saves: its container is the one whose A:
#   drive was that folder.
#
# OPTIONS:
#   --saves
#     Delete the Wine container too.
#
# ARGUMENTS:
#   1 HOST @ssh-host
#   * GAME @steam-games

(use hey)
(import hey/steamos)
(import hey/retroid)

(defn- rm-game [host game saves?]
  (def name (game :name))
  # First: the game's folder is what says which container is its.
  (def box (retroid/container host (game :dir)))
  (steamos/remote-rm host (game :dir))
  (when (box :dir)
    (if saves?
      (steamos/remote-rm host (box :dir) (string name "'s container"))
      (echof :warn "%s's container (and saves) are still at %s:%s; --saves deletes them" name host (box :dir))))
  (echof :warn "GameNative still lists %s until its Library is next opened" name)
  (echo :check (fmt "%s ✗ %s" name host)))

(defn- rm-leftovers [host game]
  (steamos/remote-rm host (game :box) (string (game :name) "'s container"))
  (echo :check (fmt "%s's saves ✗ %s" (game :name) host)))

(defmain [_ host & games &opts saves? [--saves]]
  (when (or (nil? host) (empty? games)) (usage))
  (retroid/root! host)
  (def remotes (retroid/games host))
  # Only asked for once a name isn't a game's.
  (var leftovers nil)
  (defn leftover [name]
    (when-let [game (retroid/find-game (set leftovers (or leftovers (retroid/leftovers host))) name)]
      (unless saves?
        (abort "%s is gone from %s already, all but its saves; --saves deletes those" (game :name) host))
      (merge game {:leftover true})))
  # Every name before the first rm, or a typo in the second strands the first.
  (def found
    (seq [game :in games]
      (or (retroid/find-game remotes game)
          (leftover game)
          (abort "No game called %q on %s; `hey .retroid ls %s` knows the names" game host host))))
  (each game found
    (if (game :leftover)
      (rm-leftovers host game)
      (rm-game host game saves?))))
