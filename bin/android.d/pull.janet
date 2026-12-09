#!/usr/bin/env janet
# Pulls a PC game's save files out of GameNative on HOST.
#
# SYNOPSIS:
#   hey .android pull HOST GAME... [--force] [--direct]
#
# DESCRIPTION:
#   Pulls only the save files from HOST for GAME, up to RomM and from there
#   into my prefix, when the game has a steam shortcut (and so a prefix) on
#   this system. GAME is that shortcut's name or the game's folder on HOST;
#   `hey .android ls HOST` knows the latter. Will do nothing if RomM's or my
#   saves are newer than HOST's (use --force to override).
#
#   The saves come straight out of the game's Wine container, which takes ssh
#   getting me in as root (the sshd `hey .android sync` sets up) and the game
#   having been launched there once.
#
# OPTIONS:
#   --force
#     Overwrite saves on RomM and here even where they're newer than HOST's.
#   --direct
#     Rsync the saves straight from HOST into my prefix, without RomM.
#
# ARGUMENTS:
#   1 HOST @ssh-host
#   * GAME @steam-games

(use hey)
(use sh)
(import hey/steamos)
(import hey/android)

(defn- pull-game
  ``HOST's saves for NAME (GAMES is HOST's list) up to RomM, then down into my
  prefix when I have one. A shortcut here is optional; without one the name
  is the folder's. --direct is HOST's saves straight into my prefix.``
  [host name games force? direct?]
  (def mine (steamos/shortcut-here name))
  (def theirs
    (or (android/find-game games name)
        (when mine (android/find-game games (mine :name)))
        (abort "No game called %q on %s; `hey .android ls %s` knows the names" name host host)))
  (def title (if mine (mine :name) (theirs :name)))
  (def local (when mine (steamos/prefix-here mine)))
  (def box (android/container host (theirs :dir)))
  (unless (box :user) (abort "%s" (android/launch-hint title)))
  (def src (string host ":" (box :user)))
  (defn fetch [dest force?]
    (steamos/rsync-saves :fetch title host src dest :force? force?))
  (if direct?
    (fetch (or local (abort "%s has no prefix here; launch it once so there's somewhere to put the saves" title))
           force?)
    # RomM first, so a game it doesn't know stops this before the device is read.
    (let [entry ((steamos/romm-entries [title]) title)
          scratch (path :cache "romm" "saves" (android/folder-name title))]
      ($? rm -rf ,scratch)
      (do? $ mkdir -p ,scratch)
      # Into a dir I just emptied; nothing there to be newer.
      (fetch scratch true)
      (def uploaded (steamos/romm-saves title scratch entry :direction :upload :force? force?))
      (if local
        (steamos/romm-saves title local uploaded :direction :download :force? force?)
        (echof :warn "%s has no prefix here; its save is on RomM, and `hey .steamos pull romm %q` brings it down once it has one"
               title title))))
  (echo :check (fmt "%s ← %s" title host)))

(defmain [_ host & games &opts force? [--force] direct? [--direct]]
  (when (or (nil? host) (empty? games)) (usage))
  (android/root! host)
  (def remotes (android/games host))
  (each game games
    (pull-game host game remotes force? direct?)))
