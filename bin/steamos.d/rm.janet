#!/usr/bin/env janet
# Remove a non-Steam game from HOST: shortcut, files and art.
#
# SYNOPSIS:
#   hey .steamos rm HOST GAME... [--saves] [-g]
#
# DESCRIPTION:
#   Steam lacks a "uninstall game" for non-steam games, so I use this. Steam's
#   "remove from library" only drops the shortcut. This removes that and the
#   files, the art, and the prefix. Only use this on games added through `hey
#   .steamos push`. Also supports Android HOSTs (using GameNative), which deletes
#   the game from ~/GameNative/CustomGames. DOES NOT TOUCH SAVES ON ROMM.
#
#   On those, --saves deletes the game's Wine container if ssh gets me in as
#   root (the sshd `hey .retroid sync` sets up). If not, only the exports in
#   ~/Download/GameNative/<GAME>/ are in reach, and the actual saves have to
#   be deleted through GameNative's UI.
#
# OPTIONS:
#   --saves
#     Delete the Proton prefix too.
#   -g, --gamenative
#     Treat HOST as an Android/GameNative device (skipping auto-detection).
#
# ARGUMENTS:
#   1 HOST @ssh-host
#   * GAME @steam-games

(use hey)
(use sh)
(import hey/steamos)
(import hey/retroid)

(defn- rm-game-pc [host shortcut roots uid saves?]
  (def name (shortcut :name))
  (def appid (shortcut :appid))
  (def start-dir (string/trimr (shortcut :start-dir) "/"))
  (if (some |(string/has-prefix? (string $0 "/") start-dir) roots)
    (steamos/remote-rm host start-dir)
    (echof :warn "%s runs from %s, which push didn't make; leaving it alone" name start-dir))
  (if (dryrun?)
    (printf "steam: RemoveShortcut %d (%s)" appid name)
    (steamos/cdp-eval host (steamos/remove-js appid)))
  (unless (do? $? ssh ,host ,(string "rm -f " (string/join (steamos/art-globs steamos/remote-steam-dir uid appid) " ")))
    (abort "Couldn't delete %s's art on %s" name host))
  (def prefix (path/join steamos/remote-steam-dir "steamapps/compatdata" (string appid)))
  (if saves?
    (steamos/remote-rm host prefix (string name "'s prefix"))
    (echof :warn "%s's prefix (and saves) are still at %s:%s; --saves deletes them" name host prefix))
  (echo :check (fmt "%s ✗ %s (%d)" name host appid)))

(defn- rm-game-android [host game saves?]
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

(defmain [_ host & games &opts saves? [--saves] gamenative? [-g --gamenative]]
  (when (or (nil? host) (empty? games)) (usage))
  (defn lookup
    "Each of GAMES in REMOTES, by FIND; or an abort naming the first that isn't."
    [remotes find what]
    (seq [game :in games]
      (or (find remotes game)
          (abort "No %s called %q on %s; `hey .steamos ls %s` knows the names" what game host host))))
  (case (steamos/host-kind host gamenative?)
    :romm
    (abort "%s holds saves, not games; delete those in its UI" host)

    :android
    (each game (lookup (retroid/games host) retroid/find-game "game")
      (rm-game-android host game saves?))

    (do
      (def uid (steamos/user-id (steamos/steam-dir)))
      (def shortcuts (lookup (steamos/remote-shortcuts host uid) steamos/find-shortcut "shortcut"))
      (unless (dryrun?) (steamos/ensure-debugging host))
      (def home (steamos/remote-home host))
      (def roots (distinct [(steamos/remote-games-dir host home) (path/join home "Games")]))
      (each shortcut shortcuts
        (rm-game-pc host shortcut roots uid saves?)))))
