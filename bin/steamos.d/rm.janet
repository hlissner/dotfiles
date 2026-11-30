#!/usr/bin/env janet
# Remove a non-Steam game from HOST: shortcut, files and art.
#
# SYNOPSIS:
#   hey .steamos rm HOST GAME... [--saves]
#
# DESCRIPTION:
#   Steam lacks a "uninstall game" for non-steam games, so I use this. Steam's
#   "remove from library" only drops the shortcut. This removes that and the
#   files, the art, and the prefix. Only use this on games added through `hey
#   .steamos push`. An Android HOST (GameNative) is `hey .retroid rm`'s. DOES
#   NOT TOUCH SAVES ON ROMM.
#
# OPTIONS:
#   --saves
#     Delete the Proton prefix too.
#
# ARGUMENTS:
#   1 HOST @ssh-host
#   * GAME @steam-games

(use hey)
(use sh)
(import hey/steamos)

(defn- rm-game [host shortcut roots uid saves?]
  (def name (shortcut :name))
  (def appid (shortcut :appid))
  (def start-dir (string/trimr (shortcut :start-dir) "/"))
  (if (some |(string/has-prefix? (string $0 "/") start-dir) roots)
    (steamos/remote-rm host start-dir)
    (echof :warn "%s runs from %s, which push didn't make; leaving it alone" name start-dir))
  (if (dryrun?)
    (printf "steam: RemoveShortcut %d (%s)" appid name)
    (steamos/cdp-eval host (steamos/remove-js appid)))
  (unless (do? $? ssh ,;(ssh-to host) ,(string "rm -f " (string/join (steamos/art-globs steamos/remote-steam-dir uid appid) " ")))
    (abort "Couldn't delete %s's art on %s" name host))
  (def prefix (path/join steamos/remote-steam-dir "steamapps/compatdata" (string appid)))
  (if saves?
    (steamos/remote-rm host prefix (string name "'s prefix"))
    (echof :warn "%s's prefix (and saves) are still at %s:%s; --saves deletes them" name host prefix))
  (echo :check (fmt "%s ✗ %s (%d)" name host appid)))

(defmain [_ host & games &opts saves? [--saves]]
  (when (or (nil? host) (empty? games)) (usage))
  (when (= :romm (steamos/host-kind host))
    (abort "%s holds saves, not games; delete those in its UI" host))
  (def uid (steamos/user-id (steamos/steam-dir)))
  (def remotes (steamos/remote-shortcuts host uid))
  (def shortcuts
    (seq [game :in games]
      (or (steamos/find-shortcut remotes game)
          (abort "No shortcut called %q on %s; `hey .steamos ls %s` knows the names" game host host))))
  (unless (dryrun?) (steamos/ensure-debugging host))
  (def home (steamos/remote-home host))
  (def roots (distinct [(steamos/remote-games-dir host home) (path/join home "Games")]))
  (each shortcut shortcuts
    (rm-game host shortcut roots uid saves?)))
