#!/usr/bin/env zsh
# Set up my Retroid Pockets with Obtainium, its Emulation Pack, my emulators and
# Moonlight.
#
# SYNOPSIS:
#   hey .retroid sync CARD...
#   hey .retroid sync HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root, which takes no unlocking:
#   Retroid's firmware will run a script as root for the asking (SELinux being
#   permissive on top). CARD, the root of a mounted SD card, is how a handheld
#   with nothing on it becomes one (see SETUP). Everything here, and
#   the rest of `hey .retroid` goes through that sshd.
#
#   Safe to re-run: every step looks at the device first and only acts on what
#   differs, so a second run changes nothing and says so by saying nothing in
#   green.
#
#   Given a CARD:
#
#   1. Puts hey/root-sshd.sh on it, which starts an sshd on port 22 that takes
#      my key and nothing else, and the sshd itself, since Android has none.
#
#      The sshd (and rsync, which `hey .retroid push` wants) are Termux's builds,
#      taken from its package repo and unpacked under /data/local/hey. No
#      Termux on the device, and no app store to get it from.
#
#   2. Makes Bios/ and Roms/ on it.
#
#   Given a HOST:
#
#   1. Makes Bios/ and Roms/ on its SD card, if they aren't there yet.
#
#   2. Brings hey/ on that card up to date, for the next boot: a new key of
#      mine, a newer sshd, or a new idea of what the script should do.
#
#   3. Installs Obtainium and the apps in the table below, each at its latest
#      release and with Obtainium named as its installer, which is what lets
#      Obtainium update them later without asking.
#
#   4. Grants Obtainium, RetroArch and Argosy the permissions they'd otherwise
#      nag for.
#
#   5. Has Obtainium track those apps, along with the rest of the Emulation
#      Pack if it tracks nothing yet.
#
#   6. Points RetroArch (BIOS, file browser, RetroAchievements) at Bios/ and
#      Roms/.
#
#   7. Gives Argosy my RomM server and token, my RetroAchievements login and
#      those two folders, each only where it has none of its own: a setting
#      made on the device wins over mine.
#
#      Asks for a RomM client API token and my RetroAchievements login, only
#      for a device that lacks them. An empty answer skips that step. The
#      tokens land on the device in plaintext, which is how Argosy and
#      RetroArch keep them anyway; the RetroAchievements password goes to
#      retroachievements.org and no further.
#
#   Not handled: every emulator but RetroArch takes its game folder from
#   Android's folder picker, which leaves a grant with the system as well as
#   a setting with the app; they're listed at the end of a run. Argosy starts
#   games by path and copies BIOS files around itself, so the pickers only
#   matter for an emulator used on its own.
#
#   GitHub allows 60 unauthenticated API requests an hour and a run spends one
#   per GitHub-hosted app. $GITHUB_TOKEN, if set, lifts that.
#
# SETUP:
#   For a handheld with nothing on it but Wi-Fi.
#
#   1. Format an SD card:
#
#        sudo parted -s /dev/sdX mklabel msdos mkpart primary 1MiB 100%
#        sudo mkfs.exfat -L RETROID /dev/sdX1
#
#   2. Mount the SD card here.
#
#   3. Bootstrap it (with sudo sshd):
#
#        hey .retroid sync /run/media/$USER/CARD
#
#   4. Put it back in the handheld and run the script: Settings > Handheld
#      Settings > Advanced > Run script as root > /sdcard/hey/root-sshd.sh.
#
#      Must be done after every reboot.
#
#   5. From here: `hey .retroid sync HOST`.
#
#   Leaves a watcher behind that toggles airplane mode once its screen has been
#   off for five minutes (and little-to-no Wi-Fi traffic). Turns it back off
#   when the screen turns on. An ssh session keeps the thing awake (and the
#   watcher off) by itself, for as long as it lasts and 90 seconds after; use
#   `hey .retroid wakelock --on HOST` to keep it awake with nobody logged in.
#
# ARGUMENTS:
#   * HOST @hosts

romm=https://romm.home.lissner.net
pubkey=${XDG_CONFIG_HOME:-$HOME/.config}/ssh/id_ed25519.pub
cache=${XDG_CACHE_HOME:-$HOME/.cache}/hey/retroid
pack=https://raw.githubusercontent.com/RJNY/Obtainium-Emulation-Pack/main
obtainium=dev.imranr.obtainium
retroarch=com.retroarch.aarch64
duckstation=com.github.stenzek.duckstation
argosy=com.nendo.argosy
moonlight=com.limelight
duotune=com.duotune
data=/data/media/0/Android/data  # /sdcard's, minus the FUSE that won't chown

# package|where|Obtainium entry|APK filter|prereleases
#
# Where: a pattern for the model (ro.product.model) it belongs on.
# Entry: nothing if the pack (or its src/applications.json, which has the
#   nightlies the pack leaves out) lists the app under its package id; the id
#   it does use if not; or OWNER/REPO for a GitHub project it hasn't heard of.
# Filter: a regex over the release's APK names, for when there's more than
#   one to an architecture. A leading ! inverts it. Obtainium gets it too:
#   with two APKs to choose from it stops to ask, every update.
# Prereleases: anything at all, to have those count: for what I'd rather run
#   ahead of its releases, and for a project that has yet to make one.
#   Obtainium gets that too, or it'd put the stable one back.
#
# The same package twice is fine so long as no model matches both.
local -a apps=(
  # First, or there'd be no installer to name for the rest.
  "$obtainium|*|ImranR98/Obtainium|arm64-v8a-release"
  "$argosy|*|||pre"
  'app.gamenative|*||!legacy|pre'
  # The pack tracks it under a made-up id, which Obtainium would never match
  # to what I install.
  "$retroarch|*|487343354"
  "$duckstation|*"
  # One build per Android release it targets, and Obtainium only updates in
  # silence what targets within three of the device's own.
  'com.armsx2|*Pocket 6*||a13'
  'com.armsx2|*Duo*||a15'
  'info.cemu.cemu|*'
  'org.dolphinemu.dolphinemu|*'
  'com.flycast.emulator|*'
  'org.ppsspp.ppsspp|*'
  'org.vita3k.emulator|*'
  # Another made-up id. This one Obtainium does correct, once it has
  # installed the thing itself and seen what's inside.
  'dev.eden.eden_emulator.nightly|*|dev.eden.eden_nightly'
  'org.azahar_emu.azahar|*Duo*'
  'me.magnum.melonds|*Duo*'
  'io.github.kyannon.gbads|*Duo*|kyannon/gba-ds'
  'com.khumam.gbaduo|*Duo*|khumam/gba-duo'
  'org.ppsspp.ppssppduo|*Duo*|mkaflowski/PPSSPP-Duo'
  # Not an emulator: gives each of the Duo's panels its own white point, since
  # no two of them left the factory agreeing on one.
  "$duotune|*Duo*|NouraWhyNot/DuoTune||pre"
  # udon's Sunshine on the other end. The root build wants a su I don't have.
  "$moonlight|*||nonRoot"
)

function root {  # COMMAND < STDIN
  # Android's tools ahead of whatever else an older sshd of mine has on PATH.
  hey.ssh $stage -o BatchMode=yes -o User=root -p $port $host "PATH=/system/bin:\$PATH; $*"
}

function dev {  # COMMAND
  # ssh eats stdin, loops' included, unless it's given its own.
  root "$@" </dev/null
}

function entry-for {  # PACKAGE [ENTRY] [FILTER] [PRERELEASES]
  # autoApkFilterByArch is Obtainium's default, but only where it gets to fill
  # the defaults in, and I'm not sure a link's import is such a place.
  jq -ce --arg pkg $1 --arg ref "${2-}" --arg filter "${3-}" --arg pre "${4-}" '
    (if $ref | contains("/")
     then {url: "https://github.com/\($ref)", author: ($ref | split("/")[0]),
           name: ($ref | split("/")[1]), preferredApkIndex: 0,
           additionalSettings: "{\"autoApkFilterByArch\":true,\"versionDetection\":true}",
           categories: ["Emulator"], overrideSource: "GitHub"}
     else [.[] | select(.id == (if $ref == "" then $pkg else $ref end))][0] end)
    | select(. != null)
    | .id = $pkg
    | if $filter == "" then . else
        .preferredApkIndex = 0
        | .additionalSettings |= (fromjson
            | .apkFilterRegEx = ($filter | ltrimstr("!"))
            | .invertAPKFilter = ($filter | startswith("!"))
            | tojson)
      end
    | if $pre == "" then . else
        .additionalSettings |= (fromjson | .includePrereleases = true | tojson)
      end' $stage/catalog.json
}

function github-apk {  # ENTRY
  local repo=${$(jq -r .url <<<$1)#https://github.com/}
  local file=$cache/releases/${repo:l:gs,/,_,}.json
  # Kept a quarter of an hour, so doing the two handhelds one after the other
  # (or the same one twice) doesn't eat the hour's allowance.
  hey.fetch -m 15 $file "https://api.github.com/repos/$repo/releases?per_page=10" || return
  # Obtainium's own pick, near enough: the newest release with an APK left
  # after the filter, arm64 builds over anything else.
  jq -er --argjson e $1 '
    ($e.additionalSettings | fromjson) as $s
    | def wanted: select(.name | test("\\.apk$"; "i"))
        | select(($s.apkFilterRegEx // "") as $re
                 | $re == "" or ((.name | test($re)) != ($s.invertAPKFilter // false)));
      def arm64: if any(.[]; .name | test("arm64|aarch64"; "i"))
                 then map(select(.name | test("arm64|aarch64"; "i")))
                 else map(select(.name | test("armeabi|arm32|armv7|x86"; "i") | not)) end;
      first(.[] | select(.draft | not)
            | select(($s.includePrereleases // false) or (.prerelease | not))
            | [.assets[] | wanted] | arm64 | select(length > 0)
            | (.[$e.preferredApkIndex // 0] // .[0]).browser_download_url)' $file
}

function scraped-apk {  # ENTRY
  # The pack's HTML entries, read the way Obtainium reads them: follow each
  # intermediateLink, then take the last link standing. Enough of its scraper
  # for the handful I install, and no more.
  local url page step re origin base i arm64='(arm64|ARM64|aarch64|AArch64)'
  local -a headers=() steps links
  url=$(jq -r .url <<<$1)
  for step in ${(f)"$(jq -r '.additionalSettings | fromjson | .requestHeader[]?.requestHeader // empty' <<<$1)"}; do
    headers+=( -H $step )
  done
  steps=( ${(f)"$(jq -c '.additionalSettings | fromjson
    | (.intermediateLink // [])[], .
    | {re: ((.customLinkFilterRegex // "") | if . == "" then "\\.apk$" else . end),
       sort: (if .skipSort then "none" elif .sortByLastLinkSegment then "last" else "all" end),
       reverse: (.reverseSort // false), anywhere: (.matchLinksOutsideATags // false)}' <<<$1)"} )
  for step in $steps; do
    page=$(curl -fsSL $headers $url) || return
    links=()
    [[ $(jq -r .anywhere <<<$step) == true ]] \
      || links=( ${(f)"$(grep -oiP 'href\s*=\s*["'\'']\K[^"'\'']+' <<<$page)"} )
    # Dolphin's "page" is a scrap of JSON with no <a> in sight, and Obtainium
    # copes without being told to look outside them, so so do I.
    (( $#links )) || links=( ${(f)"$(grep -oP 'https?://[^\s"'\''<>\\]+' <<<$page)"} )
    url=${url%%\?*}
    origin=${url%%/*}//${${url#*://}%%/*}
    base=$url
    [[ $url == *://*/* ]] && base=${url%/*}
    links=( ${links//&amp;/&} )
    for (( i = 1; i <= $#links; i++ )); do
      case $links[i] in
        http://*|https://*) ;;
        //*) links[i]=https:$links[i] ;;
        /*)  links[i]=$origin$links[i] ;;
        *)   links[i]=$base/$links[i] ;;
      esac
    done
    re=$(jq -r .re <<<$step)
    links=( ${(f)"$(print -rl -- $links | grep -P -- $re | case $(jq -r .sort <<<$step) in
      none) cat ;;
      last) awk -F/ '{ print $NF "\t" $0 }' | sort -V | cut -f2- ;;
      *)    sort -V ;;
    esac)"} )
    (( $#links )) || return
    [[ ${(M)links:#*$~arm64*} ]] && links=( ${(M)links:#*$~arm64*} )
    url=$links[-1]
    [[ $(jq -r .reverse <<<$step) == true ]] && url=$links[1]
  done
  print -r -- $url
}

function fields {  # SPEC
  # A row of the table, into the caller's $pkg, $where, $ref, $filter and $pre.
  IFS='|' read -r pkg where ref filter pre <<<$1
}

# All keyed by the table's row, a package alone not being one.
typeset -A entries apks urls
function resolve {  # SPEC
  (( $+apks[$1] )) && return
  local entry url file pkg where ref filter pre
  fields $1
  entry=$(entry-for $pkg "$ref" "$filter" "$pre") || { hey.error "$pkg: the pack has no such entry"; return 1 }
  if [[ $(jq -r .overrideSource <<<$entry) == GitHub ]]; then
    url=$(github-apk $entry)
  else
    url=$(scraped-apk $entry)
  fi
  [[ $url ]] || { hey.error "$pkg: couldn't find its latest APK"; return 1 }
  # Named for the URL, since half of these call every release ppsspp.apk, and
  # for the filter, so two rows of one package don't prune each other.
  pkg+=${filter:+.${filter//[^[:alnum:]]/}}
  file=$(print -rn -- $url | md5sum)
  file=$cache/$pkg-$file[1,8].apk
  [[ -f $file ]] || hey.echo "  fetching ${url:t}"
  hey.fetch $file $url || { hey.error "$pkg: couldn't download $url"; return 1 }
  rm -f $cache/$pkg-*.apk(Ne:'[[ $REPLY != $file ]]':)
  entries[$1]=$entry urls[$1]=$url apks[$1]=$file
}

function install {  # PACKAGE SPEC
  # Compared by checksum against what's on the device: I'd need aapt to learn
  # an APK's version, and half of these don't put it in the file name.
  local theirs mine installer why
  local -a by=()
  theirs=$(dev "f=\$(pm path $1 | sed -n '1s/^package://p'); [ -n \"\$f\" ] && sha256sum \"\$f\"")
  installer=${${(M)${(f)"$(dev "pm list packages -i $1")"}:#package:$1 *}##*installer=}
  [[ $1 == $obtainium ]] || by=(-i $obtainium)
  mine=$(sha256sum <$apks[$2])
  if [[ ${theirs%% *} != ${mine%% *} ]]; then
    why=${theirs:+-> }
  elif [[ $by && $installer != $obtainium ]]; then
    why='Obtainium made the installer of '
  else
    return 0
  fi
  hey.echo -c green "  $why${urls[$2]:t}"
  [[ ${HEYDRYRUN:-} ]] && return
  local out
  root "cat >/data/local/tmp/hey.apk" <$apks[$2] \
    && out=$(dev "pm install -r $by /data/local/tmp/hey.apk 2>&1")
  dev "rm -f /data/local/tmp/hey.apk"
  # A downgrade or a foreign signature, mostly. Neither is mine to force.
  [[ $out == Success* ]] || { hey.error "  ${out:-couldn't send it}"; return 1 }
  changed=1
}

function allow {  # PACKAGE APPOP...
  local op
  for op in ${@:2}; do
    [[ $(dev "appops get $1 $op") == *"$op: allow"* ]] && continue
    hey.echo -c green "  $1: $op"
    [[ ${HEYDRYRUN:-} ]] || dev "appops set --uid $1 $op allow" || hey.error "  Couldn't allow it"
  done
}

function notify {  # PACKAGE
  # A runtime permission only since Android 13; before that there's no asking.
  (( sdk >= 33 )) || return 0
  [[ $(dev "dumpsys package $1") == *'POST_NOTIFICATIONS: granted=true'* ]] && return
  hey.echo -c green "  $1: POST_NOTIFICATIONS"
  [[ ${HEYDRYRUN:-} ]] || dev "pm grant $1 android.permission.POST_NOTIFICATIONS" \
    || hey.error "  Couldn't grant it"
}

function owner {  # PACKAGE
  # Its uid, with the group everything under Android/data has (ext_data_rw).
  print -r -- "$(dev "stat -c %u /data/data/$1"):1078"
}

function write-if-changed {  # FILE OLD < CONTENT
  local new pkg=${${1#$data/}%%/*}
  new=$(cat)
  [[ $new == $2 ]] && return
  hey.echo -c green "  ${1#$data/}"
  [[ ${HEYDRYRUN:-} ]] && return
  # Whoever owns it writes it back out as it quits, over mine. Shot dead it
  # can't. And root's files are root's, which is no use to the app.
  dev "am force-stop $pkg"
  # -R from the top: on a fresh install mkdir made every dir on the way down.
  print -r -- $new | root "mkdir -p ${1:h} && cat >$1 && chown -R $(owner $pkg) $data/$pkg && chmod 660 $1" \
    || hey.error "  Couldn't write it"
}

function byte {  # N
  printf "\\x$(printf %02x $1)"
}

function varint {  # N
  local n=$1
  while (( n > 127 )); do byte $(( n & 127 | 128 )); (( n >>= 7 )); done
  byte $n
}

function pref {  # KEY (-b | STRING)
  # One entry of a Jetpack DataStore's PreferenceMap, which is protobuf: a
  # map<string, Value>, where Value's field 5 is a string and its field 1 a
  # bool (-b: true). Appended to the file it's a merge, protobuf letting the
  # last of a map's duplicate keys win. Lengths under 128 except the outer
  # one, hence the one sum.
  local LC_ALL=C v=2
  [[ $2 == -b ]] || v=$(( 1 + ($#2 > 127 ? 2 : 1) + $#2 ))
  byte 10; varint $(( 2 + $#1 + 1 + (v > 127 ? 2 : 1) + v ))
  byte 10; varint $#1; print -rn -- $1
  byte 18; varint $v
  if [[ $2 == -b ]]; then byte 8; byte 1; else byte 42; varint $#2; print -rn -- $2; fi
}

# The root sshd my Retroids get. `sshd-stage` leaves what belongs in hey/ on a
# card in $stage/hey.

termux=https://packages.termux.dev/apt/termux-main
oled=/sys/class/enhance_color_class/enhance_color_device/enhance_color
# Retroid's runner feeds a script to a fresh shell a line at a time, so no
# variable, redirect or heredoc outlives its line. Hence one line, which runs
# the rest properly, from whichever card it's on.
launcher='for d in /mnt/media_rw/*/hey; do /system/bin/sh $d/root-sshd.payload >$d/root-sshd.log 2>&1; done'

function sshd-stage {
  bundle || return
  mkdir -p $stage/hey
  # Linked, not copied: it's 16M, and everything that reads it follows links.
  ln -sf $cache/bundle.tar $stage/hey/bundle.tar
  print -r -- $launcher >$stage/hey/root-sshd.sh
  # What the payload needs of mine goes in front, so the rest can be sh as sh
  # is written.
  print -rl -- '#!/system/bin/sh' "port=$port" "oled=$oled" "key=${(qq)"$(<$pubkey)"}" >$stage/hey/root-sshd.payload
  cat >>$stage/hey/root-sshd.payload <<'EOF'
# Installed by `hey .retroid sync`: a root sshd on $port that takes my key and
# nothing else, until the next reboot. Everything it needs is beside this file.
PATH=/system/bin
S=${0%/*}
D=/data/local/hey
U=$D/usr
mkdir -p $D && chmod 700 $D || exit 1
rm -rf $U && tar x -f $S/bundle.tar -C $D || exit 1
# sshd refuses to start without the first, and to log anyone in without it
# being root's alone.
mkdir -p $U/var/empty $U/var/run $U/tmp && chmod 755 $U/var/empty && chmod 1777 $U/tmp || exit 1
echo "$key" >$D/authorized_keys
cat >$D/sshd_config <<CONF
Port $port
HostKey $D/host_key
PidFile none
AuthorizedKeysFile $D/authorized_keys
StrictModes no
PermitRootLogin prohibit-password
PasswordAuthentication no
KbdInteractiveAuthentication no
SshdSessionPath $U/libexec/sshd-session
SshdAuthPath $U/libexec/sshd-auth
Subsystem sftp $U/libexec/sftp-server
SetEnv PATH=$U/bin:/system/bin LD_LIBRARY_PATH=$U/lib HOME=$D TMPDIR=/data/local/tmp
ForceCommand /system/bin/sh $D/awake.sh
CONF
# What every session runs through: the thing dozes off between two commands
# with its screen off, and the next handshake times out on a sleeping sshd. So
# a wake lock for as long as the session's process lives, and a minute and a
# half past it, to see a script through to its next command. One that expires
# by itself, so a session that dies badly can't leave the thing up all night.
# Its own sh, not a subshell: mksh's keeps the session's stdout open behind a
# redirect, and ssh waits on that until the sleep is done.
cat >$D/awake.sh <<'AWAKE'
/system/bin/sh -c 'while kill -0 $0 2>/dev/null; do echo "hey-ssh 90000000000" >/sys/power/wake_lock; sleep 60; done' $$ </dev/null >/dev/null 2>&1 &
case $SSH_ORIGINAL_COMMAND in
  '') exec /system/bin/sh -l ;;
  *) exec /system/bin/sh -c "$SSH_ORIGINAL_COMMAND" ;;
esac
AWAKE
chmod 600 $D/authorized_keys $D/sshd_config $D/awake.sh
# While I'm in here as root: OLED Ultra Black Mode (Settings > Handheld
# Settings > Advanced). Its switch remembers being on, the panel doesn't, so
# every boot comes up with it off again -- same node its switch writes.
echo 0x1 >$oled 2>/dev/null || echo "no $oled; not an OLED?"
# Both by name, not a pidfile: /data outlives a reboot, and after one that
# pid is somebody else's. As root I'd be killing who knows what.
cp $S/airplane.sh $D/airplane.sh || exit 1
pkill -f $D/airplane.sh
setsid sh $D/airplane.sh </dev/null >/dev/null 2>&1 &
export LD_LIBRARY_PATH=$U/lib
[ -f $D/host_key ] || $U/bin/ssh-keygen -q -t ed25519 -N '' -f $D/host_key || exit 1
# The listener only: whoever's logged in is an sshd-session, and stays.
pkill -f "$U/bin/sshd -f $D/sshd_config"
$U/bin/sshd -f $D/sshd_config -E $D/sshd.log && echo "root sshd is up on port $port"
EOF
  cat >$stage/hey/airplane.sh <<'EOF'
#!/system/bin/sh
# Installed by `hey .retroid sync`: airplane mode while the screen is off.
PATH=/system/bin
mine=/data/local/hey/airplane.mine
since= bytes=
# Nothing but builtins while the screen is on, and frozen with everything
# else while the thing is suspended, so it costs nothing to leave running.
while sleep 5; do
  read off </sys/class/backlight/panel0-backlight/bl_power
  if [ "$off" = 0 ]; then
    since=
    # Only what I turned on: airplane mode set by hand is none of my business.
    # The marker outlives me, so my successor cleans up after a reboot.
    [ -f $mine ] && cmd connectivity airplane-mode disable && rm -f $mine
    continue
  fi
  [ -f $mine ] && continue
  # `hey .retroid wakelock`'s lock, or an ssh session's own: I'm in here with
  # the screen off, and typing doesn't add up to a megabyte.
  read locks </sys/power/wake_lock
  case " $locks " in *" hey-wakelock "*|*" hey-ssh "*) since=; continue ;; esac
  # Not a count of naps: those stop with the clock they're counted on. This
  # one keeps time through suspend.
  read now _ </proc/uptime; now=${now%.*}
  read rx </sys/class/net/wlan0/statistics/rx_bytes
  read tx </sys/class/net/wlan0/statistics/tx_bytes
  [ -n "$since" ] || { since=$now bytes=$((rx + tx)); continue; }
  [ $((now - since)) -ge 300 ] || continue
  # An idle association is good for a few hundred K in that time. A megabyte
  # is something I'd rather it finished.
  if [ $((rx + tx - bytes)) -lt 1048576 ] && [ "$(settings get global airplane_mode_on)" = 0 ]; then
    cmd connectivity airplane-mode enable && touch $mine
  else
    since=$now bytes=$((rx + tx))
  fi
done
EOF
}

function needed {  # ELF...
  readelf -d "$@" 2>/dev/null | sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p'
}

function bundle {
  # Termux's sshd and rsync, with the libraries they ask for, as usr/ in a
  # tar. Rebuilt only when the repo has a newer package of any of them.
  local index=$cache/Packages src=$stage/debs/data/data/com.termux/files/usr out=$stage/bundle/usr f lib
  hey.requires ar readelf perl
  hey.fetch $index $termux/dists/stable/main/binary-aarch64/Packages || return
  local -a debs=( ${(f)"$(awk -v want='openssh rsync' '
    /^Package: /  { p = $2 }
    /^Depends: /  { sub(/^Depends: /, ""); dep[p] = $0 }
    /^Filename: / { file[p] = $2 }
    END {
      n = split(want, q, " "); for (i = 1; i <= n; i++) todo[q[i]] = 1
      do { more = 0
        for (p in todo) if (!(p in done)) { done[p] = 1; more = 1
          m = split(dep[p], d, /, */)
          # Of "a | b", a. And no version constraints: the repo has one of each.
          for (j = 1; j <= m; j++) { x = d[j]; sub(/ *[|(].*/, "", x); if (x != "") todo[x] = 1 } }
      } while (more)
      for (p in done) print file[p] }' $index | sort)"} )
  (( $#debs > 2 )) || return
  # The number is this recipe's: bump it when what follows changes.
  local -a made=( recipe-2 $debs )
  [[ -s $cache/bundle.tar && ${(F)made} == "$(<$cache/bundle.debs)" ]] 2>/dev/null && return
  hey.echo "  building it from $#debs of Termux's packages"
  mkdir -p $cache/debs $stage/debs $out/{bin,libexec,lib,etc/ssh}
  for f in $debs; do
    [[ -s $cache/debs/${f:t} ]] || hey.fetch $cache/debs/${f:t} $termux/$f || return
    ar p $cache/debs/${f:t} data.tar.xz | tar xJ -C $stage/debs || return
  done
  for f in $cache/debs/*(N); do (( $debs[(I)*/${f:t}] )) || rm -f $f; done
  cp $src/bin/{sshd,ssh-keygen,rsync} $out/bin/ \
    && cp $src/libexec/{sshd-session,sshd-auth,sftp-server} $out/libexec/ \
    && cp $src/etc/ssh/moduli $out/etc/ssh/ || return
  # Each library under the name it's asked for by, the packages' own being
  # mostly symlinks to something versioned. What they don't have is Android's.
  local -a need=( $(needed $out/bin/* $out/libexec/*) ) seen=()
  while (( $#need )); do
    lib=$need[1]; need=( ${need:1} )
    (( $seen[(Ie)$lib] )) && continue
    seen+=( $lib )
    [[ -e $src/lib/$lib ]] || continue
    cp -L $src/lib/$lib $out/lib/$lib || return
    need+=( $(needed $out/lib/$lib) )
  done
  # Every one of these has Termux's prefix compiled into it: where sshd
  # looks for its privsep dir (and won't start without), its moduli, its
  # helpers, the shell it logs me into. There's no Termux, so each such
  # string is rewritten where it lies to my prefix -- a shorter one, so it
  # fits, padded out with NULs -- and the shells to Android's own.
  perl -0pi -e '
      s{([^\0]*/data/data/com\.termux/files/(?:usr|home)[^\0]*)\0}{
        my $new = $1; my $len = length $new;
        $new =~ s{/data/data/com\.termux/files/usr/bin/(?:bash|login|sh)(?=\z| )}{/system/bin/sh}g;
        $new =~ s{/data/data/com\.termux/files/usr}{/data/local/hey/usr}g;
        $new =~ s{/data/data/com\.termux/files/home}{/data/local/hey}g;
        $new . ("\0" x ($len - length($new) + 1))
      }ge' $out/bin/* $out/libexec/* $out/lib/* || return
  grep -aq '/system/bin/sh' $out/libexec/sshd-session \
    && ! grep -aqE 'com\.termux/files/(usr|home)' $out/bin/* $out/libexec/* \
    || { hey.error "Couldn't repoint sshd at my prefix; has Termux moved its own?"; return 1 }
  # The same bytes from the same packages, whichever machine built it, or
  # every handheld would get all 16M again for nothing.
  tar cf $cache/bundle.tar.part --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
      -C $stage/bundle usr && mv -f $cache/bundle.tar.part $cache/bundle.tar \
    && print -rl -- $made >$cache/bundle.debs
}

port=22  # what the root sshd listens on, and my ssh config expects of these
(( $# )) || hey.abort "No card or host given"
[[ -f $pubkey ]] || hey.abort "No $pubkey for the handheld to let in"

hey.requires curl jq ssh tar

stage=$(mktemp -d) || exit 1
trap 'rm -rf $stage' EXIT
mkdir -p $cache

hey.echo -c blue "# Fetching the root sshd"
sshd-stage || hey.abort "Couldn't put the sshd bundle together"
local -a sshd=( $stage/hey/*(:t) )

local -a hosts=()
for target in "${@%/}"; do
  [[ -d $target ]] || { hosts+=( $target ); continue }
  # Only something mounted: a typo'd path shouldn't end with a sshd in my
  # home directory.
  mountpoint -q $target || hey.abort "$target isn't a mounted card"
  echo
  hey.echo -c blue "# Preparing $target"
  for f in $sshd; do
    cmp -s $stage/hey/$f $target/hey/$f && continue
    hey.echo -c green "  hey/$f"
    [[ ${HEYDRYRUN:-} ]] || { mkdir -p $target/hey && cp $stage/hey/$f $target/hey/$f } || hey.abort "Couldn't write it"
  done
  for dir in Bios Roms; do
    [[ -d $target/$dir ]] && continue
    hey.echo -c green "  $dir/"
    [[ ${HEYDRYRUN:-} ]] || mkdir $target/$dir
  done
  [[ ${HEYDRYRUN:-} ]] || sync
  hey.echo "Put it in the handheld, then: Settings > Handheld Settings > Advanced > Run script" \
    "as root > hey/root-sshd.sh on the card. After that it's \`hey .retroid sync HOST\`."
done
(( $#hosts )) || exit 0

hey.echo -c blue "# Fetching the Emulation Pack"
hey.fetch $cache/pack.json $pack/obtainium-emulation-pack-latest.json \
  && hey.fetch $cache/src.json $pack/src/applications.json \
  || hey.abort "Couldn't download the pack"
# The pack proper is what Obtainium gets wholesale. Its source has more in it,
# with additionalSettings not yet flattened to the string Obtainium wants.
jq '.apps' $cache/pack.json >$stage/pack.json \
  && jq -s '.[0] as $pack | $pack + [.[1].apps[] | select(.id as $id | all($pack[]; .id != $id)) | del(.meta)
                   | .additionalSettings |= if type == "object" then tojson else . end]' \
       $stage/pack.json $cache/src.json >$stage/catalog.json \
  || hey.abort "Couldn't read the pack; layout changed?"

for host in $hosts; do
  # The uid, not the name: Termux's sshd lets anyone in as "root".
  [[ $(dev 'id -u' 2>/dev/null) == 0 ]] || hey.abort \
    "No root sshd on $host. Run hey/root-sshd.sh off its SD card: Settings > Handheld" \
    "Settings > Advanced > Run script as root. A card without one gets it from" \
    "\`hey .retroid sync CARD\`."
done

# Unset, not empty: that's how hey.ask -o tells never asked from skipped.
unset token ra_user ra_pass ra_token
failed=
for host in $hosts; do
  model=$(dev "getprop ro.product.model")
  sdk=$(dev "getprop ro.build.version.sdk")
  echo
  hey.echo -c blue "# Provisioning $model ($host)"
  changed=

  hey.echo "SD card"
  local -a cards=( ${(M)${(f)"$(dev "sm list-volumes public")"}:#* mounted *} )
  sd=${cards[1]##* }
  if [[ ! $sd ]]; then
    hey.error "  No SD card in it, and that's where everything goes"
    failed=1
    continue
  fi
  # The card as root sees it, without the FUSE in between.
  card=/mnt/media_rw/$sd
  sd=/storage/$sd
  for dir in Bios Roms; do
    dev "test -d $card/$dir" && continue
    hey.echo -c green "  $sd/$dir"
    [[ ${HEYDRYRUN:-} ]] || dev "mkdir -p $card/$dir" || hey.error "  Couldn't create it"
  done

  # Kept current, for the next boot: a new key of mine, a newer sshd, or a
  # new idea of what the script should do.
  hey.echo "Root sshd script"
  theirs=$(dev "cd $card/hey 2>/dev/null && sha256sum $sshd 2>/dev/null")
  ours=$(cd $stage/hey && sha256sum $sshd)
  if [[ $theirs != $ours ]]; then
    hey.echo -c green "  $sd/hey"
    [[ ${HEYDRYRUN:-} ]] || tar ch -C $stage/hey $sshd \
      | root "mkdir -p $card/hey && tar x -o -C $card/hey" || { hey.error "  Couldn't write it"; failed=1 }
  fi

  local -a mine=()
  for spec in $apps; do
    fields $spec
    [[ $model == $~where ]] || continue
    mine+=( $spec )
    hey.echo $pkg
    resolve $spec && install $pkg $spec || failed=1
  done

  # Without these its background updates are a notification I have to tap.
  hey.echo "Permissions"
  allow $obtainium REQUEST_INSTALL_PACKAGES
  notify $obtainium
  if [[ $(dev "dumpsys deviceidle whitelist") != *,$obtainium,* ]]; then
    hey.echo -c green "  $obtainium: exempt from battery optimisation"
    [[ ${HEYDRYRUN:-} ]] || dev "dumpsys deviceidle whitelist +$obtainium" >/dev/null
  fi
  # RetroArch and Argosy read plain paths, which off their own turf takes
  # all-files access. Argosy's setup won't finish without the other two.
  allow $retroarch MANAGE_EXTERNAL_STORAGE
  allow $argosy MANAGE_EXTERNAL_STORAGE GET_USAGE_STATS
  notify $argosy

  # Obtainium keeps one json per app here and rereads the lot whenever it
  # comes to the front, so a file of mine is an app it tracks. Its import
  # dialog would do the same, at a tap per batch.
  hey.echo "Obtainium"
  tracked=$data/$obtainium/files/app_data
  local -a have=( ${${(f)"$(dev "ls $tracked 2>/dev/null")"}%.json} ) skip=()
  : >$stage/mine.jsonl
  for spec in $mine; do
    fields $spec
    skip+=( $pkg )
    [[ $ref == */* ]] || skip+=( $ref )
    (( $+entries[$spec] )) || continue
    # Under either id: a pack imported by hand has RetroArch as a number.
    (( $have[(Ie)$pkg] || $have[(Ie)${ref:-$pkg}] )) || print -r -- $entries[$spec] >>$stage/mine.jsonl
  done
  # The pack wholesale only where there's nothing yet. After that an app it
  # doesn't track is as likely one I deleted, or one Obtainium has renamed to
  # the package it turned out to be, and I'd be adding it back every run.
  local -a new=( ${(f)"$(jq -c --slurpfile mine $stage/mine.jsonl --argjson fresh $(( ! $#have )) '
      $mine[], (select($fresh == 1) | .[] | select(.id as $id | $ARGS.positional | index($id) | not))' \
    $stage/pack.json --args $skip)"} )
  if (( $#new )); then
    hey.echo -c green "  $#new app(s) to track"
    if [[ ! ${HEYDRYRUN:-} ]]; then
      # tar, to send the lot down one pipe; it rewrites these files, so
      # they have to be its own.
      rm -rf $stage/track && mkdir $stage/track
      for entry in $new; do print -r -- $entry >$stage/track/$(jq -r .id <<<$entry).json; done
      dev "am force-stop $obtainium"
      tar c -C $stage/track . | root "mkdir -p $tracked && tar x -o -C $tracked \
          && chown -R $(owner $obtainium) $data/$obtainium && chmod 660 $tracked/*.json" \
        && changed=1 || { hey.error "  Couldn't write them"; failed=1 }
    fi
  fi
  # Has it notice what I installed behind its back, and what's newer.
  [[ $changed ]] && dev "am start -a android.intent.action.VIEW -d obtainium://refresh" >/dev/null

  # Only once it's installed: its uid is who the file has to belong to, and
  # dirs I'd have made under Android/data for nobody would be root's.
  hey.echo "RetroArch"
  if dev "test -d /data/data/$retroarch"; then
    cfg=$data/$retroarch/files/retroarch.cfg
    old=$(dev "cat $cfg 2>/dev/null")
    local -a lines=( ${(f)old} ) want=(
      system_directory $sd/Bios
      rgui_browser_directory $sd/Roms
      cheevos_enable true
    )
    if [[ ${${(M)lines:#cheevos_token = *}#*= } == (|\"\") ]] && hey.ra-login hey-retroid; then
      want+=( cheevos_username $ra_user cheevos_token $ra_token )
    fi
    # (i) is one past the end when there's no such line, which appends.
    for key value in "$want[@]"; do lines[${lines[(i)$key = *]}]="$key = \"$value\""; done
    print -rl -- $lines | write-if-changed $cfg $old
  fi

  # Its settings are a DataStore in its private data: one file for the app,
  # one per RomM account once there is one, which is where the
  # RetroAchievements login moves to. So a key in either is a key it has.
  hey.echo "Argosy"
  prefs=/data/data/$argosy/files/datastore
  if dev "test -d /data/data/$argosy"; then
    keys=$(dev "cat $prefs/*.preferences_pb 2>/dev/null | grep -aoE 'romm_token|ra_token|rom_storage_path|custom_bios_path' | sort -u")
    local -a seed=()
    if [[ $keys != *romm_token* ]]; then
      hey.ask -o -s token "RomM client API token for $romm (empty to skip)"
      [[ ${token-} ]] && seed+=( romm_url $romm romm_token $token )
    fi
    [[ $keys != *ra_token* ]] && hey.ra-login hey-retroid && seed+=( ra_username $ra_user ra_token $ra_token )
    [[ $keys != *rom_storage_path* ]] && seed+=( rom_storage_path $sd/Roms rom_storage_path_confirmed -b )
    [[ $keys != *custom_bios_path* ]] && seed+=( custom_bios_path $sd/Bios )
    if (( $#seed )); then
      for key value in $seed; do hey.echo -c green "  $key"; done
      if [[ ! ${HEYDRYRUN:-} ]]; then
        # Running, it would write its own idea of the file back over mine.
        dev "am force-stop $argosy"
        for key value in $seed; do pref $key $value; done \
          | root "mkdir -p $prefs && cat >>$prefs/settings.preferences_pb \
              && chown -R \$(stat -c %u:%g /data/data/$argosy) /data/data/$argosy/files && chmod 600 $prefs/settings.preferences_pb" \
          || { hey.error "  Couldn't write them"; failed=1 }
      fi
    fi
  fi

  # Only the names the pack gives them; where each hides its picker is
  # between me and its settings screen.
  local -a pickers=()
  for spec in $mine; do
    fields $spec
    [[ $pkg == ($obtainium|$argosy|$retroarch|$moonlight|$duotune|app.gamenative) ]] && continue
    (( $+entries[$spec] )) && pickers+=( "$(jq -r .name <<<$entries[$spec])" )
  done
  hey.echo "Left for you, on the device"
  hey.echo "  Game folder ($sd/Roms), via each one's folder picker: ${(j:, :)pickers}"
done

[[ ! $failed ]]
