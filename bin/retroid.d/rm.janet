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
#   --saves deletes the game's Wine container too if ssh gets me in as root
#   (the sshd `hey .retroid sync` sets up). If not, only the exports in
#   Download/GameNative/GAME/ are in reach, and the actual saves have to be
#   deleted through GameNative's UI.
#
# OPTIONS:
#   --saves
#     Delete the Wine container (and exported saves) too.
#
# ARGUMENTS:
#   1 HOST @ssh-host
#   * GAME @steam-games

(use hey)
(import hey/steamos)
(import hey/retroid)

(defn- rm-game [host game saves?]
  (def name (game :name))
  (def mailbox (retroid/mailbox-dir name))
  # First: the game's folder is what says which container is its.
  (def box (retroid/container host (game :dir)))
  (steamos/remote-rm host (game :dir))
  (when (box :dir)
    (if saves?
      (steamos/remote-rm host (box :dir) (string name "'s container"))
      (echof :warn "%s's container (and saves) are still at %s:%s; --saves deletes them" name host (box :dir))))
  (if saves?
    (steamos/remote-rm host mailbox (string name "'s mailbox"))
    (when (game :mbx)
      (echof :warn "%s's exported saves are still at %s:%s; --saves deletes them" name host mailbox)))
  (if (box :root)
    (echof :warn "GameNative still lists %s until its Library is next opened" name)
    (echof :warn "GameNative still lists %s, and its container holds the real saves; remove both in its UI" name))
  (echo :check (fmt "%s ✗ %s" name host)))

(defmain [_ host & games &opts saves? [--saves]]
  (when (or (nil? host) (empty? games)) (usage))
  (retroid/android! host)
  (def remotes (retroid/games host))
  # Every name before the first rm, or a typo in the second strands the first.
  (def found
    (seq [game :in games]
      (or (retroid/find-game remotes game)
          (abort "No game called %q on %s; `hey .retroid ls %s` knows the names" game host host))))
  (each game found
    (rm-game host game saves?)))
