#!/usr/bin/env janet
# Pulls a non-Steam PC game's save files from HOST.
#
# SYNOPSIS:
#   hey .steamos pull HOST GAME... [--force] [--direct] [-g]
#
# DESCRIPTION:
#   Pulls only the save files from HOST for GAME, to this system. Saves go
#   through RomM too. GAME is a non-steam shortcut name; use `hey .steamos ls` to
#   look those up. Will do nothing if local saves are newer than the remote's
#   (use --force to override).
#
#   On an Android HOST (GameNative) the saves come straight out of the game's
#   Wine container, if ssh gets me in as root (the sshd `hey .retroid sync`
#   sets up). If it doesn't they're whatever is in Download/GameNative/GAME/:
#   use GameNative's Export Files interface before running this command.
#
# OPTIONS:
#   --force
#     Overwrite saves on RomM and here even where they're newer than HOST's.
#   --direct
#     Rsync the saves straight from HOST without uploading to RomM.
#   -g, --gamenative
#     Treat HOST as an Android/GameNative device without questioning it.
#
# ARGUMENTS:
#   1 HOST @steam-host
#   * GAME @steam-games

(use hey)
(use sh)
(import hey/steamos)
(import hey/retroid)

(defn- shortcut-here
  "My shortcut called NAME, or whose folder on a Retroid would be; nil otherwise."
  [name]
  (def shortcuts (steamos/local-shortcuts))
  (or (steamos/find-shortcut shortcuts name)
      (let [lower (string/ascii-lower name)]
        (find |(= lower (string/ascii-lower (retroid/folder-name ($0 :name)))) shortcuts))))

(defn- shortcut-here! [name]
  (or (shortcut-here name)
      (abort "No shortcut called %q here; `hey .steamos ls` knows the names" name)))

(defn- local-saves
  "Where SHORTCUT's saves go here, which has to exist already."
  [shortcut]
  (or (steamos/prefix-here shortcut)
      (abort "%s has no prefix here; launch it once so there's somewhere to put the saves" (shortcut :name))))

(defn- resolve
  ``NAME here and on HOST (REMOTES is HOST's shortcuts): {:mine :theirs :local},
  the two shortcuts and my prefix's user dir, every one of which has to exist.``
  [host name remotes]
  (def mine (shortcut-here! name))
  (def theirs
    (or (steamos/find-shortcut remotes (mine :name))
        (abort "No shortcut called %q on %s; `hey .steamos ls %s` knows the names" (mine :name) host host)))
  {:mine mine :theirs theirs :local (local-saves mine)})

(defn- pull-game
  ``HOST's saves for GAME (from resolve) to here: through RomM -- up from
  HOST, down into my prefix -- when ENTRY is RomM's side of it, straight by
  rsync otherwise.``
  [host game force? &opt entry]
  (def {:mine mine :theirs theirs :local local} game)
  (def name (mine :name))
  (def remote (steamos/prefix-dir steamos/remote-steam-dir (theirs :appid)))
  (if entry
    (steamos/romm-saves name local (steamos/romm-saves name remote entry :host host :direction :upload :force? force?)
                      :direction :download :force? force?)
    (steamos/rsync-saves :fetch name host (string host ":" remote) local :force? force?))
  (echo :check (fmt "%s ← %s (%d)" name host (theirs :appid))))

(defn- pull-game-android
  ``HOST's export of NAME (GAMES is HOST's list) up to RomM, then down into my
  prefix when I have one. A shortcut here is optional; without one the name
  is the folder's. --direct is the export straight into my prefix.``
  [host name games force? direct?]
  (def mine (shortcut-here name))
  (def theirs
    (or (retroid/find-game games name)
        (when mine (retroid/find-game games (mine :name)))
        (abort "No game called %q on %s; `hey .steamos ls %s` knows the names" name host host)))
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

(defmain [_ host & games &opts force? [--force] direct? [--direct] gamenative? [-g --gamenative]]
  (when (or (nil? host) (empty? games)) (usage))
  (def kind (steamos/host-kind host gamenative?))
  (when (and (= kind :romm) direct?)
    (abort "%s isn't an ssh host; --direct needs one" host))
  (case kind
    :romm
    # Every name and prefix checks out before RomM is asked for anything.
    (let [games* (seq [g :in games] (let [m (shortcut-here! g)] [m (local-saves m)]))
          entries (steamos/romm-entries (map |(get-in $0 [0 :name]) games*))]
      (each [mine local] games*
        (steamos/romm-saves (mine :name) local (entries (mine :name)) :direction :download :force? force?)
        (echo :check (fmt "%s ← %s" (mine :name) host))))

    :android
    (let [remotes (retroid/games host)]
      (each game games
        (pull-game-android host game remotes force? direct?)))

    # Likewise, and HOST's shortcuts come first: a game it hasn't got is the
    # likelier typo.
    (let [remotes (steamos/remote-shortcuts host)
          games* (seq [g :in games] (resolve host g remotes))
          entries (if direct? {} (steamos/romm-entries (map |(get-in $0 [:mine :name]) games*)))]
      (each game games*
        (pull-game host game force? (entries (get-in game [:mine :name])))))))
