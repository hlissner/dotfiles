#!/usr/bin/env janet
# Install a PC game from RomM into GameNative on HOST, saves included.
#
# SYNOPSIS:
#   hey .android push HOST GAME... [-e EXE] [--no-saves] [--force] [--direct]
#
# DESCRIPTION:
#   Installs a game from RomM (see `hey .steamos ls romm` to list them) to an
#   Android HOST running GameNative that ssh gets me into as root (my handhelds,
#   once `hey .android sync`'s sshd is up; a Steam machine is `hey .steamos
#   push`'s). The game must be stored as a zip or 7z file (iso's are
#   refused), which is extracted locally in ~/.cache/hey/romm/ before it is
#   pushed over ssh. If my NAS is hooked up at /media/nas, then game archives
#   are copied from there instead of downloaded from the romm server.
#
#   Games are deployed to GameNative/CustomGames/GAME on HOST's SD card, a
#   folder GameNative scans on its own (open its library once), and the saves
#   -- the user dir, as a tree -- straight into the game's Wine container,
#   which takes the game having been launched once: until then there's no
#   container, and the saves wait for the next push.
#
#   The saves are my prefix's if the game has a steam shortcut on this system,
#   and RomM's newest otherwise.
#
# OPTIONS:
#   -e, --exe PATH
#     The exe to run, relative to the game dir. Only needed when the archive holds
#     more than one and no shortcut here settles it; one GAME at a time.
#   --no-saves
#     The game only.
#   --force
#     Overwrite saves on HOST even where they're newer than mine.
#   --direct
#     Copy my shortcut's start dir as it stands; RomM is never asked.
#
# ARGUMENTS:
#   1 HOST @ssh-host
#   * GAME @steam-games

(use hey)
(use sh)
(import hey/steamos)
(import hey/android)

(defn- romm-save-here
  ``RomM's newest save of GAME, unpacked under the cache for a host that can't
  run the helper; nil when RomM holds none.``
  [game entry]
  (if (nil? (entry :latest))
    (echof :warn "%s has no proton save on RomM yet, and no prefix here; nothing to send" (game :name))
    (let [dir (path :cache "romm" "saves" (android/folder-name (game :name)))]
      ($? rm -rf ,dir)
      (steamos/romm-saves (game :name) dir entry :direction :download :mkpath? true)
      (when (or (dryrun?) (path/directory? dir))
        dir))))

(defn- push-game [host game games-dir &named saves? force? entry]
  (def name (game :name))
  (def folder (android/folder-name name))
  (def {:dir remote-dir} (steamos/relocate game games-dir folder))
  (steamos/copy-game host game remote-dir)
  (echo :g (android/setup-hint games-dir))
  (when saves?
    (def src (or (steamos/prefix-here game)
                 (if entry
                   (romm-save-here game entry)
                   (echof :warn "%s has no prefix here (never launched?); no saves to send" name))))
    (def box (if (dryrun?) {} (android/container host remote-dir)))
    (cond
      (nil? src) nil

      # Root's files would be root's, which GameNative couldn't write to,
      # hence --chown. No -l: Wine's aliases are its own to make.
      (box :user)
      (steamos/rsync-saves :send name host src (string host ":" (box :user))
                           :force? force? :links? false :chown (box :owner))

      (dryrun?)
      (printf "saves: %s to %s's container on %s, once it has one" (path/abbrev src) name host)

      (echo :warn (android/launch-hint name))))
  (echo :check (fmt "%s → %s" name host)))

(defmain [_ host & games &opts
          exe       [-e --exe path]
          no-saves? [--no-saves]
          force?    [--force]
          direct?   [--direct]]
  (when (or (nil? host) (empty? games)) (usage))
  (def [targets roms] (steamos/push-targets games :local? direct? :exe exe))
  # Only now, every name having checked out. A dry run never talks to HOST,
  # so it's taken on faith, and its card is anyone's guess.
  (unless (dryrun?) (android/root! host))
  (def entries
    (if (or direct? no-saves?) {} (steamos/romm-entries (map |($0 :name) targets) :roms roms)))
  (def games-dir (if (dryrun?) (string "$SDCARD/" android/games-subdir) (android/games-dir host)))
  (each game targets
    (push-game host game games-dir :saves? (not no-saves?) :force? force? :entry (entries (game :name)))))
