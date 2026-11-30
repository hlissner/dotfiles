#!/usr/bin/env janet
# Pulls a PC game's save files out of GameNative on HOST.
#
# SYNOPSIS:
#   hey .retroid pull HOST GAME... [--force] [--direct]
#
# DESCRIPTION:
#   Pulls only the save files from HOST for GAME, up to RomM and from there
#   into my prefix, when the game has a steam shortcut (and so a prefix) on
#   this system. GAME is that shortcut's name or the game's folder on HOST;
#   `hey .retroid ls HOST` knows the latter. Will do nothing if RomM's or my
#   saves are newer than HOST's (use --force to override).
#
#   The saves come straight out of the game's Wine container, which takes ssh
#   getting me in as root (the sshd `hey .retroid sync` sets up) and the game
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
(import hey/retroid)

(defn- pull-game
  ``HOST's saves for NAME (GAMES is HOST's list) up to RomM, then down into my
  prefix when I have one. A shortcut here is optional; without one the name
  is the folder's. --direct is HOST's saves straight into my prefix.``
  [host name games force? direct?]
  (def mine (steamos/shortcut-here name))
  (def theirs
    (or (retroid/find-game games name)
        (when mine (retroid/find-game games (mine :name)))
        (abort "No game called %q on %s; `hey .retroid ls %s` knows the names" name host host)))
  (def title (if mine (mine :name) (theirs :name)))
  (def local (when mine (steamos/prefix-here mine)))
  (def box (retroid/container host (theirs :dir)))
  (unless (box :user) (abort "%s" (retroid/launch-hint title)))
  (def src (string host ":" (box :user)))
  (defn fetch [dest force?]
    (steamos/rsync-saves :fetch title host src dest :force? force?))
  (if direct?
    (fetch (or local (abort "%s has no prefix here; launch it once so there's somewhere to put the saves" title))
           force?)
    # RomM first, so a game it doesn't know stops this before the device is read.
    (let [entry ((steamos/romm-entries [title]) title)
          scratch (path :cache "romm" "saves" (retroid/folder-name title))]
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
  (retroid/root! host)
  (def remotes (retroid/games host))
  (each game games
    (pull-game host game remotes force? direct?)))
