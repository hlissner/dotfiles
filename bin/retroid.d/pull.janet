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
#   The saves come straight out of the game's Wine container, if ssh gets me in
#   as root (the sshd `hey .retroid sync` sets up). If it doesn't they're
#   whatever is in Download/GameNative/GAME/: use GameNative's Export Files
#   interface before running this command.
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
  ``HOST's export of NAME (GAMES is HOST's list) up to RomM, then down into my
  prefix when I have one. A shortcut here is optional; without one the name
  is the folder's. --direct is the export straight into my prefix.``
  [host name games force? direct?]
  (def mine (steamos/shortcut-here name))
  (def theirs
    (or (retroid/find-game games name)
        (when mine (retroid/find-game games (mine :name)))
        (abort "No game called %q on %s; `hey .retroid ls %s` knows the names" name host host)))
  (def title (if mine (mine :name) (theirs :name)))
  (def local (when mine (steamos/prefix-here mine)))
  # As root, out of its container; otherwise whatever I exported by hand.
  (def box (retroid/container host (theirs :dir)))
  (cond
    (box :user) nil
    (box :root) (abort "%s" (retroid/launch-hint title))
    (not (theirs :mbx)) (abort "%s has no export on %s. %s" title host (retroid/export-hint (theirs :name))))
  (def src (string host ":" (or (box :user) (retroid/mailbox-dir (theirs :name)))))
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
  (retroid/android! host)
  (def remotes (retroid/games host))
  (each game games
    (pull-game host game remotes force? direct?)))
