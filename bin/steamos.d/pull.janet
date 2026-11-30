#!/usr/bin/env janet
# Pulls a non-Steam PC game's save files from HOST.
#
# SYNOPSIS:
#   hey .steamos pull HOST GAME... [--force] [--direct]
#
# DESCRIPTION:
#   Pulls only the save files from HOST for GAME, to this system. Saves go
#   through RomM too. GAME is a non-steam shortcut name; use `hey .steamos ls` to
#   look those up. Will do nothing if local saves are newer than the remote's
#   (use --force to override). An Android HOST (GameNative) is `hey .retroid
#   pull`'s. Pull from `romm` (a special target) to bring RomM's save down.
#
# OPTIONS:
#   --force
#     Overwrite saves on RomM and here even where they're newer than HOST's.
#   --direct
#     Rsync the saves straight from HOST without uploading to RomM.
#
# ARGUMENTS:
#   1 HOST @steam-host
#   * GAME @steam-games

(use hey)
(use sh)
(import hey/steamos)

(defn- resolve
  ``NAME here and on HOST (REMOTES is HOST's shortcuts): {:mine :theirs :local},
  the two shortcuts and my prefix's user dir, every one of which has to exist.``
  [host name remotes]
  (def mine (steamos/shortcut-here! name))
  (def theirs
    (or (steamos/find-shortcut remotes (mine :name))
        (abort "No shortcut called %q on %s; `hey .steamos ls %s` knows the names" (mine :name) host host)))
  {:mine mine :theirs theirs :local (steamos/local-saves mine)})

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

(defmain [_ host & games &opts force? [--force] direct? [--direct]]
  (when (or (nil? host) (empty? games)) (usage))
  (def kind (steamos/host-kind host))
  (when (and (= kind :romm) direct?)
    (abort "%s isn't an ssh host; --direct needs one" host))
  (case kind
    :romm
    # Every name and prefix checks out before RomM is asked for anything.
    (let [games* (seq [g :in games] (let [m (steamos/shortcut-here! g)] [m (steamos/local-saves m)]))
          entries (steamos/romm-entries (map |(get-in $0 [0 :name]) games*))]
      (each [mine local] games*
        (steamos/romm-saves (mine :name) local (entries (mine :name)) :direction :download :force? force?)
        (echo :check (fmt "%s ← %s" (mine :name) host))))

    # Likewise, and HOST's shortcuts come first: a game it hasn't got is the
    # likelier typo.
    (let [remotes (steamos/remote-shortcuts host)
          games* (seq [g :in games] (resolve host g remotes))
          entries (if direct? {} (steamos/romm-entries (map |(get-in $0 [:mine :name]) games*)))]
      (each game games*
        (pull-game host game force? (entries (get-in game [:mine :name])))))))
