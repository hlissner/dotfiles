# lib/hey/android.janet
#
# For handling my Android handhelds (Retroids, an Odin; they run Windows games
# through GameNative) over ssh. GameNative has no API and keeps each game's
# Wine container -- so its saves -- under /data/data/app.gamenative, where
# only root can reach. Which ssh is: the sshd `hey .android sync` leaves a
# script for (port 22; up until the next reboot). Nothing here works as anyone
# less, or tries to: `root!` is the first thing every script asks. Games go to
# <SD>/GameNative/CustomGames, which GameNative scans unasked, and saves
# straight in and out of the container.

(use ./.)
(use sh)

(def games-subdir "GameNative/CustomGames")

(def- containers "/data/data/app.gamenative/files/imagefs_shared/home")

(def- user-subdir ".wine/drive_c/users/xuser")

(defn container
  ``The Wine container GameNative made for the game in DIR on HOST, as {:dir
  :user :owner}: the container, the Windows user dir in it and the uid:gid
  everything in there has to belong to; all nil until the game has been
  launched there. GameNative numbers a custom game when it first scans it,
  and writes the number to DIR/.gamenative.``
  [host dir]
  (def out @"")
  ($? ssh ,;(ssh-to host)
      ,(string "id=$(sed -n 's/.*\"appId\":\\([0-9][0-9]*\\).*/\\1/p' " (shell-quote (path/join dir ".gamenative")) " 2>/dev/null); "
               "c=" containers "/xuser-CUSTOM_GAME_$id; "
               "[ -n \"$id\" ] && [ -d \"$c/" user-subdir "\" ] && printf '%s\\n%s\\n' \"$c\" \"$(stat -c %u:%g \"$c\")\"; exit 0")
      > ,out)
  (def [dir owner] (string/split "\n" (string out)))
  (if (empty? (or dir ""))
    {}
    {:dir dir :user (path/join dir user-subdir) :owner owner}))

(defn launch-hint [name]
  (fmt "%s has no container yet. Launch it once in GameNative (after opening its Library, so it's scanned), then run this again."
       name))

(defn setup-hint [games-dir]
  (fmt "In GameNative: open the Library once to make it scan %s." games-dir))

(defn folder-name
  "Return a normalized folder name that appeases exFAT and GameNative."
  [name]
  (->> name
       (string/replace-all ": " " - ")
       (string/replace-all ":" " -")
       (peg/replace-all '(set "\"*/<>?\\|") "")
       (string)
       (string/trim)))

(defn android? [host]
  (def out @"")
  # Not uname -o: Android's own says "Toybox", only Termux's "Android".
  ($? ssh ,;(ssh-to host) "[ -e /system/build.prop ] && echo Android" > ,out)
  (= (string/trim (string out)) "Android"))

(defn root!
  ``HOST had better be an Android that ssh gets me into as root: `hey
  .android` has nothing to say to a Deck, and nothing it can do as anyone
  less. The uid, not the name: Termux's sshd lets anyone in as "root" and
  means none of it.``
  [host]
  (def out @"")
  ($? ssh ,;(ssh-to host) "[ -e /system/build.prop ] && id -u" > ,out)
  (def uid (string/trim (string out)))
  (case uid
    "0" nil
    "" (abort "%s isn't an Android; `hey .steamos` is for what runs Steam" host)
    (abort (string "ssh got me into %s as uid %s, not root. Its root sshd is `hey .android sync`'s: run Download/hey/root-sshd.sh "
                   "off its SD card (Settings > Handheld Settings > Advanced > Run script as root)")
           host uid)))

(defn games-dir [host]
  (def out @"")
  (unless ($? ssh ,;(ssh-to host)
              "for d in /storage/*/; do case $d in /storage/emulated/|/storage/self/) ;; *) printf '%s\\n' \"${d%/}\";; esac; done"
              > ,out)
    (abort "Couldn't list /storage on %s" host))
  (def roots (filter |(not (empty? $0)) (string/split "\n" (string out))))
  (case (length roots)
    0 (abort (string "No SD card in %s. GameNative moves games on internal storage into its private "
                     "data dir on first launch, where nothing can update them, so games only go on a card")
             host)
    1 (path/join (first roots) games-subdir)
    (abort "More than one external volume on %s: %s" host (string/join roots ", "))))

(defn games
  ``The game folders on HOST's SD card, as @[{:name :dir :exe :box}]: the folder
  name (the title GameNative shows), the first .exe within two levels, and
  whether it has a container yet, i.e. has ever been launched.``
  [host]
  (def dir (games-dir host))
  (def out @"")
  (unless ($? ssh ,;(ssh-to host)
              ,(string "cd " (shell-quote dir) " 2>/dev/null || exit 0; "
                       "for g in */; do g=${g%/}; "
                       "e=$(find \"$g\" -maxdepth 2 -iname '*.exe' 2>/dev/null | head -n1); "
                       "[ -n \"$e\" ] || continue; "
                       "id=$(sed -n 's/.*\"appId\":\\([0-9][0-9]*\\).*/\\1/p' \"$g/.gamenative\" 2>/dev/null); "
                       "b=0; [ -n \"$id\" ] && [ -d \"" containers "/xuser-CUSTOM_GAME_$id/" user-subdir "\" ] && b=1; "
                       "printf '%s\\t%s\\t%s\\n' \"$g\" \"$e\" \"$b\"; done")
              > ,out)
    (abort "Couldn't list %s on %s" dir host))
  (seq [line :in (string/split "\n" (string out)) :unless (empty? line)
        :let [[name exe box] (string/split "\t" line)]]
    {:name name :dir (path/join dir name) :exe (path/join dir exe) :box (= box "1")}))

(defn find-game
  "The game in GAMES whose folder is NAME or NAME's folder-name, case insensitively."
  [games name]
  (def wanted (map string/ascii-lower [name (folder-name name)]))
  (find |(index-of (string/ascii-lower ($0 :name)) wanted) games))

(defn- drive-a
  ``The folder a container's A: drive is, by name: the game's, which is the
  only place GameNative writes down whose container this is. DRIVES is its
  .container's, every drive run together: "D:/a/bE:/cA:/d/Game".``
  [drives]
  (when-let [i (last (string/find-all "A:/" drives))]
    (def tail (string/slice drives (+ i 2)))
    (def next-drive (peg/find '(* (range "AZ") ":/") tail))
    (path/basename (if next-drive (string/slice tail 0 next-drive) tail))))

(defn leftovers
  ``What HOST still has of games whose folders are gone, as @[{:name :box}]:
  each Wine container no .gamenative on the card lays claim to, under the
  name of the folder it was made for. Once that's deleted nothing else knows
  which container was its.``
  [host]
  (def dir (shell-quote (games-dir host)))
  (def out @"")
  ($? ssh ,;(ssh-to host)
      # A file at a time: none of them ends in a newline, and two run together
      # are one line with one appId to sed. Miss one and its game's container
      # is up for deletion under whatever name it remembers.
      ,(string "live=\" $(for g in " dir "/*/.gamenative; do sed -n 's/.*\"appId\":\\([0-9][0-9]*\\).*/\\1/p' \"$g\" 2>/dev/null; echo; done | tr '\\n' ' ') \"; "
               "for c in " containers "/xuser-CUSTOM_GAME_*; do "
               "[ -f \"$c/.container\" ] || continue; case $live in *\" ${c##*_} \"*) continue;; esac; "
               "printf '%s\\t%s\\n' \"$c\" \"$(tr -d '\\n' <\"$c/.container\")\"; done; :")
      > ,out)
  (seq [line :in (string/split "\n" (string out))
        :let [[box conf] (string/split "\t" line 0 2)
              name (when conf (drive-a (get (try (json/decode conf) ([_] {})) "drives" "")))]
        :when name]
    {:name name :box box}))
