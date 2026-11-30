#!/usr/bin/env janet
# Install a non-Steam PC game from RomM to HOST, saves included.
#
# SYNOPSIS:
#   hey .steamos push HOST GAME... [-e EXE] [-c TOOL] [-l OPTS] [--no-art] [--no-saves] [--seed] [--force] [--direct]
#
# DESCRIPTION:
#   Installs a game from RomM (see `hey .steamos ls romm` to list them) to a
#   remote SteamOS HOST with sshd running (an Android running GameNative is
#   `hey .retroid push`'s). The game must be stored as a zip or 7z file (iso's
#   are refused), which is extracted locally in ~/.cache/hey/romm/ before it is
#   pushed over ssh. If my NAS is hooked up at /media/nas, then game archives
#   are copied from there instead of downloaded from the romm server.
#
#   On HOST (CEF debugger must be on) it's then registered in the running Steam
#   over the CEF debugger. If the game has a steam shortcut on this system, its
#   art, save files, and proton prefix go with it.
#
#   Push to `romm` (a special target) to upload a game's local save(s) to RomM
#   directly.
#
# OPTIONS:
#   -e, --exe PATH
#     The exe to run, relative to the game dir. Only needed when the archive holds
#     more than one and no shortcut here settles it; one GAME at a time.
#   -c, --compat TOOL
#     Compat tool to pin, e.g. proton_experimental (the default) or GE-Proton.
#     An empty string leaves Steam to its default.
#   -l, --launch-options OPTS
#     Launch options for the shortcut on HOST. Default: none. The local ones
#     are never copied; mine are gamescope flags for this monitor.
#   --no-art
#     Don't send the custom artwork.
#   --no-saves
#     Game and shortcut only.
#   --seed
#     Create the prefix's user dir and send the saves even if the game has
#     never run on HOST. Proton's first run fills in around existing files.
#   --force
#     Overwrite saves on RomM and on HOST even where they're newer than mine.
#   --direct
#     Copy the shortcut's start dir and rsync its saves straight to HOST, as
#     before RomM; nothing is downloaded or uploaded.
#
# ARGUMENTS:
#   1 HOST @steam-host
#   * GAME @steam-games

(use hey)
(use sh)
(import hey/steamos)
(import hey/romm)

(defn- push-saves [host game remote entry &named seed? force?]
  (def name (game :name))
  (def local (when (game :appid) (steamos/prefix-dir (steamos/steam-dir) (game :appid))))
  (steamos/romm-saves name remote
                    (if local (steamos/romm-saves name local entry :direction :upload :force? force?) entry)
                    :host host :direction :download :force? force? :mkpath? seed?))

(defn- push-game [host game dest &named compat launch-options art? saves? seed? force? entry]
  (def dir (steamos/steam-dir))
  (def uid (steamos/user-id dir))
  (def {:dir remote-dir :exe remote-exe} (steamos/relocate game dest))
  # The game first: a shortcut to files that never arrived is worse than no
  # shortcut.
  (steamos/copy-game host game remote-dir)
  (def art (if (and art? (game :appid)) (steamos/artwork dir uid (game :appid) (game :icon)) @[]))
  (def reply
    (if (dryrun?)
      (do (printf "steam: AddShortcut %q exe=%q dir=%q opts=%q compat=%q art=%s"
                  (game :name) remote-exe remote-dir launch-options compat
                  (string/join (map |(string ($0 :type)) art) ","))
          {:appid 0 :created true :exe remote-exe})
      (steamos/cdp-eval host (steamos/register-js {:name (game :name)
                                               :exe remote-exe
                                               :start-dir remote-dir
                                               :launch-options launch-options
                                               :compat compat
                                               :art (steamos/encode-art art)}))))
  (def appid (reply :appid))
  (echof :g "%s: %s on %s as %d" (game :name) (if (reply :created) "added" "already") host appid)
  (unless (= (reply :exe) remote-exe)
    (echof :warn "%s's shortcut on %s ran %s; it now runs %s, and the old copy is still there"
           (game :name) host (reply :exe) remote-exe))
  (when saves?
    (def local (steamos/prefix-here game))
    (def remote (steamos/prefix-dir steamos/remote-steam-dir appid))
    (cond
      entry
      (push-saves host game remote entry :seed? seed? :force? force?)

      (nil? local)
      (echof :warn "%s has no prefix here (never launched?); no saves to send" (game :name))

      (and (not seed?) (not (dryrun?)) (not (steamos/remote-has-prefix? host appid)))
      (echof :warn "%s has no prefix on %s yet. Launch it there once, then push again (or --seed)"
             (game :name) host)

      (steamos/rsync-saves :send (game :name) host local (string host ":" remote)
                           :force? force? :mkpath? seed?)))
  (echo :check (fmt "%s → %s (%d)" (game :name) host appid)))

(defmain [_ host & games &opts
          exe            [-e --exe path]
          compat         [-c --compat tool]
          launch-options [-l --launch-options opts]
          no-art?        [--no-art]
          no-saves?      [--no-saves]
          seed?          [--seed]
          force?         [--force]
          direct?        [--direct]]
  (when (or (nil? host) (empty? games)) (usage))
  (def romm? (= host romm/pseudo-host))
  (when (and romm? direct?)
    (abort "%s isn't an ssh host; --direct needs one" host))
  (when (and romm? no-saves?)
    (abort "Saves are all %s takes; nothing to do with --no-saves" host))
  (def dir (steamos/steam-dir))
  (def [targets roms] (steamos/push-targets games :local? (or direct? romm?) :exe exe))
  # Only now, every name having checked out. And quietly: a dry run never
  # talks to HOST.
  (def kind (steamos/host-kind host (dryrun?)))
  (when (and romm? (or compat launch-options no-art? seed?))
    (echo :warn "RomM has no compat tools, launch options, art or prefixes to seed; -c/-l/--no-art/--seed ignored"))
  (def entries
    (if (or direct? no-saves?) {} (steamos/romm-entries (map |($0 :name) targets) :roms roms)))
  (case kind
    :romm
    (each game targets
      (steamos/romm-saves (game :name) (steamos/prefix-dir dir (game :appid)) (entries (game :name))
                        :direction :upload :force? force?)
      (echo :check (fmt "%s → %s" (game :name) host)))

    (do
      (def home (if (dryrun?) "$HOME" (steamos/remote-home host)))
      (unless (dryrun?) (steamos/ensure-debugging host))
      (def dest (if (dryrun?) "$STEAM_LIBRARY/Games" (steamos/remote-games-dir host home)))
      (each game targets
        (push-game host game dest
                   :compat (or compat "proton_experimental")
                   :launch-options (or launch-options "")
                   :art? (not no-art?)
                   :saves? (not no-saves?)
                   :seed? seed?
                   :force? force?
                   :entry (entries (game :name)))))))
