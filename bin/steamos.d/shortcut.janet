#!/usr/bin/env janet
# Add a program that's already on HOST to its Steam, artwork and all.
#
# SYNOPSIS:
#   hey .steamos shortcut HOST NAME EXE [-l OPTS] [-a DIR] [-i ICON]
#
# DESCRIPTION:
#   For what `push` has no business installing: a frontend, a launcher,
#   whatever `hey .steamos sync` just put there. EXE is a path on HOST, and
#   NAME is what Steam will call it. Registered in the running Steam over its
#   CEF debugger (which must be on), so nothing needs restarting.
#
#   A shortcut called NAME that's there already is left exactly as it is,
#   whatever it runs.
#
# OPTIONS:
#   -l, --launch-options OPTS
#     What Steam puts after EXE. For a flatpak, EXE is flatpak and this is
#     the `run APP ...`.
#   -a, --art DIR
#     A folder here with any of capsule, wide, hero and logo in it, each a
#     .png or a .jpg.
#   -i, --icon PATH
#     Its icon: a file on HOST, since Steam won't be handed one any other way.
#
# ARGUMENTS:
#   1 HOST @ssh-host

(use hey)
(use sh)
(import hey/steamos)

# SetCustomArtworkForApp's asset types. No 4, the icon's: SteamOS files that
# one over the wide one.
(def- kinds {"capsule" 0 "hero" 1 "logo" 2 "wide" 3})

(defn- art-in [dir]
  (seq [[kind type] :pairs kinds
        ext :in ["png" "jpg"]
        :let [file (path/join dir (string kind "." ext))]
        :when (path/file? file)]
    {:type type :ext ext :path file}))

(defn- there-js [name]
  (string "collectionStore.allAppsCollection.allApps.some("
          "a => a.app_type === 1073741824 && a.display_name === " (json/encode name) ")"))

(defmain [_ host name exe &opts
          launch-options [-l --launch-options opts]
          art  [-a --art dir]
          icon [-i --icon path]]
  (when (or (nil? host) (nil? name) (nil? exe)) (usage))
  (when (and art (not (path/directory? art)))
    (abort "No folder at %s" art))
  (def images (if art (art-in art) @[]))
  (when (dryrun?)
    (printf "steam: AddShortcut %q exe=%q opts=%q icon=%q art=%s"
            name exe (or launch-options "") (or icon "") (string/join (sort (map |(string ($0 :type)) images)) ","))
    (exit 0))
  (steamos/ensure-debugging host)
  (if (steamos/cdp-eval host (there-js name))
    (echof "%s is in %s's Steam already" name host)
    (let [reply (steamos/cdp-eval host (steamos/register-js {:name name
                                                             :exe exe
                                                             :start-dir (path/dirname exe)
                                                             :launch-options launch-options
                                                             :art (steamos/encode-art images)}))
          appid (reply :appid)]
      (when icon
        (steamos/cdp-eval host (string "SteamClient.Apps.SetShortcutIcon(" appid ", " (json/encode icon) ")")))
      (echo :check (fmt "%s → %s (%d)" name host appid)))))
