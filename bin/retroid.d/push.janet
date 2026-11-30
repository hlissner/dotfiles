#!/usr/bin/env janet
# Install a PC game from RomM into GameNative on HOST, saves included.
#
# SYNOPSIS:
#   hey .retroid push HOST GAME... [-e EXE] [--no-saves] [--force] [--direct]
#
# DESCRIPTION:
#   Installs a game from RomM (see `hey .steamos ls romm` to list them) to an
#   Android HOST running GameNative, with sshd running (my Retroids; a Steam
#   machine is `hey .steamos push`'s). The game must be stored as a zip or 7z
#   file (iso's are refused), which is extracted locally in ~/.cache/hey/romm/
#   before it is pushed over ssh. If my NAS is hooked up at /media/nas, then
#   game archives are copied from there instead of downloaded from the romm
#   server.
#
#   Games are deployed to GameNative/CustomGames/GAME on HOST's SD card, a
#   folder GameNative scans on its own (open its library once), and the saves
#   -- the user dir, as a tree -- straight into the game's Wine container,
#   which takes being root there (the sshd `hey .retroid sync` sets up) and the
#   game having been launched once. Not root, they go to
#   Download/GameNative/GAME/ instead, the folder its Import Files menu and its
#   in-container file manager (D:) read from.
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
(import hey/retroid)

(defn- romm-save-here
  ``RomM's newest save of GAME, unpacked under the cache for a host that can't
  run the helper; nil when RomM holds none.``
  [game entry]
  (if (nil? (entry :latest))
    (echof :warn "%s has no proton save on RomM yet, and no prefix here; nothing to send" (game :name))
    (let [dir (path :cache "romm" "saves" (retroid/folder-name (game :name)))]
      ($? rm -rf ,dir)
      (steamos/romm-saves (game :name) dir entry :direction :download :mkpath? true)
      (when (or (dryrun?) (path/directory? dir))
        dir))))

(defn- push-game [host game games-dir &named saves? force? entry]
  (def name (game :name))
  (def folder (retroid/folder-name name))
  (def {:dir remote-dir} (steamos/relocate game games-dir folder))
  (steamos/copy-game host game remote-dir)
  (echo :g (retroid/setup-hint games-dir))
  (when saves?
    (def src (or (steamos/prefix-here game)
                 (if entry
                   (romm-save-here game entry)
                   (echof :warn "%s has no prefix here (never launched?); no saves to send" name))))
    (def box (if (dryrun?) {} (retroid/container host remote-dir)))
    (cond
      (nil? src) nil

      # As root, straight into its container. Root's files would be root's,
      # which GameNative couldn't write to, hence --chown.
      (box :user)
      (steamos/rsync-saves :send name host src (string host ":" (box :user))
                           :force? force? :links? false :chown (box :owner))

      (box :root)
      (echo :warn (retroid/launch-hint name))

      (let [remote (retroid/mailbox-dir folder)]
        # mkdir over ssh, not --mkpath: the Retroid's rsync 3.5 balks at a
        # symlinked parent. No -l: Android's shared storage can't hold symlinks.
        (steamos/remote-mkdir host remote)
        (steamos/rsync-saves :send name host src (string host ":" remote) :force? force? :links? false)
        (echo :warn (retroid/import-hint folder)))))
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
  (unless (dryrun?) (retroid/android! host))
  (def entries
    (if (or direct? no-saves?) {} (steamos/romm-entries (map |($0 :name) targets) :roms roms)))
  (def games-dir (if (dryrun?) (string "$SDCARD/" retroid/games-subdir) (retroid/games-dir host)))
  (each game targets
    (push-game host game games-dir :saves? (not no-saves?) :force? force? :entry (entries (game :name)))))
