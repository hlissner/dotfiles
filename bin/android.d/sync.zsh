#!/usr/bin/env zsh
# Set up my Android handhelds with Obtainium and Argosy, and a list of everything
# else for Obtainium to offer me.
#
# SYNOPSIS:
#   hey .android sync CARD...
#   hey .android sync [--clear] HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root, which takes no unlocking:
#   Retroid's firmware will run a script as root for the asking (SELinux being
#   permissive on top). CARD, the root of a mounted SD card, is how a handheld
#   with nothing on it becomes one (see SETUP). Everything here, and
#   the rest of `hey .android` goes through that sshd.
#
#   Safe to re-run: every step looks at the device first and only acts on what
#   differs, so a second run changes nothing and says so by saying nothing in
#   green.
#
#   Given a CARD:
#
#   1. Puts Download/hey/root-sshd.sh on it, which starts an sshd on port 22
#      that takes my key and nothing else, and the sshd itself, since Android
#      has none.
#
#      The sshd (and rsync, which `hey .android push` wants) are Termux's builds,
#      taken from its package repo and unpacked under /data/local/hey. No
#      Termux on the device, and no app store to get it from.
#
#   2. Makes Bios/ and Roms/ on it.
#
#   Given a HOST:
#
#   1. Makes Bios/ and Roms/ on its SD card, if they aren't there yet.
#
#   2. Brings Download/hey/ on that card up to date, for the next boot: a new
#      key of mine, a newer sshd, or a new idea of what the script should do.
#
#   3. Installs Obtainium and Argosy, each at its latest release, Argosy with
#      Obtainium named as its installer, which is what lets Obtainium update
#      it later without asking.
#
#      On a Duo, Better Dual Screen Assistant too, the same way, and starts
#      it if it isn't running. Started, it's enabled: it grants itself what
#      it needs, puts the stock assistant to sleep and takes over the Dual
#      Screen key, until I tell it otherwise in its own settings. It comes
#      back by itself after a reboot.
#
#   4. On a Duo, leaves the latest Turnip driver for its Adreno 722 in
#      Download/drivers/ on the card, still zipped: picking it is each
#      emulator's own business, as is clearing out the ones before it.
#
#   5. Leaves Cocoon's Interfacing icon pack in Download/icons/ on the card,
#      if there's no such folder yet: an icon, a hero and a logo per platform,
#      for Argosy's folders to wear. Mine to rearrange after that.
#
#   6. Grants Obtainium, Argosy and RetroArch (if it's there) the permissions
#      they'd otherwise nag for.
#
#   7. Flicks a few switches in Settings: charging stops at 80% and keeps to 5V,
#      and five minutes into standby everything in the background is killed, bar
#      Obtainium, Argosy and (on a Duo) that assistant. The screen goes dark
#      after two minutes, to no screen saver, the theme is the dark one, and
#      Location and the Floating Icon are off.
#
#   8. Has Obtainium track the apps in the table below and every emulator in
#      the Emulation Pack (and the nightlies only its source lists),
#      uninstalled: which of them to install, and when, is a tap in Obtainium.
#      The pack's are offered once, so one I've deleted from its list stays
#      deleted; the table's come back until their row goes. Its update checks
#      are kept to what's installed, the rest being more than GitHub answers
#      for in an hour.
#
#   9. Points RetroArch (BIOS, file browser) at Bios/ and Roms/, once I've
#      installed it.
#
#   10. Gives Argosy my RomM server's address, if it has none, and nothing
#       else: signing in to it is mine to do, as is RetroAchievements, there
#       and in RetroArch.
#
#   GitHub allows 60 unauthenticated API requests an hour and a run spends one
#   on the pack and one for each of the two it installs (five in all on a Duo).
#   $GITHUB_TOKEN, if set, lifts that.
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
#        hey .android sync /run/media/$USER/CARD
#
#   4. Put it back in the handheld and run the script: Settings > Handheld
#      Settings > Advanced > Run script as root > Download/hey/root-sshd.sh
#      on the card.
#
#      Must be done after every reboot.
#
#   5. From here: `hey .android sync HOST`.
#
#   Leaves a watcher behind that turns on airplane mode and the battery saver
#   once all its screens have been off for five minutes (and little-to-no Wi-Fi
#   traffic). Turns both back off when one turns on. An ssh session
#   keeps the thing awake (and the watcher off) by itself, for as long as it
#   lasts and 90 seconds after; use `hey .android wakelock --on HOST` to keep
#   it awake with nobody logged in.
#
# OPTIONS:
#   --clear
#     Have Obtainium forget every app that's neither installed nor in the
#     table below for that handheld, and leave the Emulation Pack's unoffered
#     this once. They stay forgotten: a later run without it only offers what
#     the pack has added since.
#
# ARGUMENTS:
#   * HOST @hosts

romm=https://romm.home.lissner.net
pubkey=${XDG_CONFIG_HOME:-$HOME/.config}/ssh/id_ed25519.pub
cache=${XDG_CACHE_HOME:-$HOME/.cache}/hey/android
pack=RJNY/Obtainium-Emulation-Pack
obtainium=dev.imranr.obtainium
retroarch=com.retroarch.aarch64
argosy=com.nendo.argosy
bdsa=com.stormpanda.betterdualscreenassistant
turnip=sherft2607/turnip-adreno722-duo
# Silk Pod, Cocoon's theme store, and the one pack of its I'm after. No Cocoon
# on these; its site's Download button asks the same of the same place.
silk=https://silk-pod-api.smokingteargas.workers.dev
icons=interfacing-icon-pack-c90ecb
data=/data/media/0/Android/data  # /sdcard's, minus the FUSE that won't chown
hey=Download/hey  # on the card; the launcher below spells it out again

# package|where|Obtainium entry|APK filter|prereleases
#
# What Obtainium tracks, on top of the pack's emulators. Only $installs get
# installed; the rest wait in its list for me.
#
# Where: a pattern for the model (ro.product.model) it belongs on.
# Entry: nothing if the pack (or its src/apps/, which has the nightlies the
#   pack leaves out) lists the app under its package id; the id
#   it does use if not; or OWNER/REPO for a GitHub project it hasn't heard of,
#   the whole URL for one on somebody's Forgejo.
# Filter: a regex over the release's APK names, for when there's more than
#   one to an architecture. A leading ! inverts it. With two APKs to choose
#   from Obtainium stops to ask, every update.
# Prereleases: anything at all, to have those count: for what I'd rather run
#   ahead of its releases, and for a project that has yet to make one.
#
# The same package twice is fine so long as no model matches both.
local -a installs=( $obtainium $argosy $bdsa )
local -a apps=(
  # First, or there'd be no installer to name for the rest.
  "$obtainium|*|ImranR98/Obtainium|arm64-v8a-release"
  "$argosy|*|||pre"
  # Better Dual Screen Assistant, in place of Retroid's own. Not an emulator,
  # and nothing the pack has heard of. One of $installs, but only a Duo has
  # a row for it.
  "$bdsa|*Duo*|stormpanda/better-dual-screen-assistant"
  # The front-end. Argosy is only here to fetch from RomM now.
  'app.gamenative|*||!legacy|pre'
  # A front-end by the pack's reckoning, not an emulator, so never offered.
  'com.neogamelab.neostation|*||arm64-v8a'
  # The pack tracks it under a made-up id, which Obtainium swaps for the real
  # one on installing it. Under that from the start, there's no second entry
  # for the pack's to become.
  "$retroarch|*|487343354"
  'com.github.stenzek.duckstation|*'
  # One build per Android release it targets, and Obtainium only updates in
  # silence what targets within three of the device's own.
  'com.armsx2|*Pocket 6*||a13'
  'com.armsx2|*Duo*||a15'
  'com.armsx3|*Pocket 6*||a13'
  'com.armsx3|*Duo*||a15'
  # ARMSX1, which got to the name first.
  'com.nanodata.armsx|*'
  'info.cemu.cemu|*'
  'org.dolphinemu.dolphinemu|*'
  'com.flycast.emulator|*'
  'org.ppsspp.ppsspp|*'
  'com.joeysretro.joey64|*|JoeysRetroHandhelds/Joey64'
  # Vita3K Plus, a fork the pack hasn't heard of. Vita3K itself it has, and
  # goes on offering.
  'org.vita3kplus.emulator|*|nckstwrt/Vita3K-Plus'
  # The pack's own, both, but in the table they survive my deleting them.
  'com.rfandango.haku_x|*'
  'xendroid.compose|*'
  # Not an emulator by the pack's reckoning, so it'd never offer it. Three of
  # its four APKs pose as a benchmark; the one that doesn't has no name to
  # filter on but the absence of theirs.
  'com.droiddeck.launcher|*||^DroidDeck-[0-9.]+\.apk$'
  # Another made-up id.
  'dev.eden.eden_emulator.nightly|*|dev.eden.eden_nightly'
  # Eden Duo, a fork that puts a per-game companion on the second screen, or
  # beside the game where there's only the one. Its gradle still claims
  # Eden's id; the APK doesn't.
  'dev.igawa6.edenduo|*Duo*|igawa6/eden-duo'
  'org.azahar_emu.azahar|*Duo*|||pre'
  # Azahar RF, beside it: a fork under an id of its own, which has only ever
  # made prereleases.
  'io.github.rfandango.azahar|*Duo*|rfandango/azahar-rf||pre'
  # WatermelonDS, whose id still says what it was forked from.
  'me.magnum.melondualds|*Duo*|||pre'
  'io.github.kyannon.gbads|*Duo*|kyannon/gba-ds'
  'com.khumam.gbaduo|*Duo*|khumam/gba-duo'
  'org.ppsspp.ppssppduo|*Duo*|mkaflowski/PPSSPP-Duo'
  # Not an emulator either, by its own account: recompiles a Switch dump into
  # an app. The id is its upstream's (nxnative) with a suffix, not its own.
  'dev.nxnative.android.peanuts|*|igawa6/peanuts-native'
  # Banana Native, off Eden's Forgejo. Previews, since they're where it took
  # this id; the last release still answers to dev.bananative.android.
  'dev.bananative.app|*|https://git.eden-emu.dev/Wick3dPhant0m/BananaNative||pre'
  # Nor this: a launcher for ports that were recompiled, decompiled or built
  # from source, which fetches them itself.
  'io.github.kalasyan.recompa|*|kalasyan/recompa'
  # Not an emulator: gives each of the Duo's panels its own white point, since
  # no two of them left the factory agreeing on one.
  'com.duotune|*Duo*|NouraWhyNot/DuoTune||pre'
  # Caps each CPU cluster's frequency, and the GPU's, per profile. A utility
  # by the pack's reckoning, so listed but never offered.
  'com.kei.pulse|*'
  # udon's Sunshine on the other end. The root build wants a su I don't have.
  'com.limelight|*||nonRoot'
)

function root {  # COMMAND < STDIN
  # Android's tools ahead of whatever else an older sshd of mine has on PATH.
  hey.ssh $stage -o BatchMode=yes -o User=root -p $port $host "PATH=/system/bin:\$PATH; $*"
}

function dev {  # COMMAND
  # ssh eats stdin, loops' included, unless it's given its own.
  root "$@" </dev/null
}

function fail {  # MESSAGE
  hey.error "  $*"
  failed=1
}

function installed {  # PACKAGE
  dev "test -d /data/data/$1"
}

function entry-for {  # PACKAGE [ENTRY] [FILTER] [PRERELEASES]
  # autoApkFilterByArch is Obtainium's default, but only where it gets to fill
  # the defaults in, and I'm not sure a link's import is such a place.
  jq -ce --arg pkg $1 --arg ref "${2-}" --arg filter "${3-}" --arg pre "${4-}" '
    (if $ref | contains("/")
     then ($ref | startswith("https://")) as $forgejo
       | {url: (if $forgejo then $ref else "https://github.com/\($ref)" end),
          author: ($ref | split("/")[-2]), name: ($ref | split("/")[-1]),
          preferredApkIndex: 0,
          additionalSettings: "{\"autoApkFilterByArch\":true,\"versionDetection\":true}",
          categories: ["Emulator"],
          # What Obtainium calls any Forgejo, after the one it knew first.
          overrideSource: (if $forgejo then "Codeberg" else "GitHub" end)}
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

function releases {  # OWNER/REPO -> FILE
  local file=$cache/releases/${1:l:gs,/,_,}.json
  # Kept a quarter of an hour, so doing the two handhelds one after the other
  # (or the same one twice) doesn't eat the hour's allowance.
  hey.fetch -m 15 $file "https://api.github.com/repos/$1/releases?per_page=10" && print -r -- $file
}

function github-apk {  # ENTRY
  local file
  file=$(releases ${$(jq -r .url <<<$1)#https://github.com/}) || return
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

function fields {  # SPEC
  # A row of the table, into the caller's $pkg, $where, $ref, $filter and $pre.
  IFS='|' read -r pkg where ref filter pre <<<$1
}

# All keyed by the table's row, a package alone not being one.
typeset -A entries apks urls
function resolve {  # SPEC
  (( $+entries[$1] )) && return
  local entry pkg where ref filter pre
  fields $1
  entry=$(entry-for $pkg "$ref" "$filter" "$pre") || { hey.error "$pkg: the pack has no such entry"; return 1 }
  entries[$1]=$entry
}

function fetch {  # SPEC
  (( $+apks[$1] )) && return
  local url file pkg=${1%%|*}
  # All of $installs live on GitHub. One of the pack's HTML sources would
  # want Obtainium's scraper redone here.
  url=$(github-apk $entries[$1])
  [[ $url ]] || { hey.error "$pkg: couldn't find its latest APK"; return 1 }
  # Named for the URL, since nobody puts a version in these.
  file=$(print -rn -- $url | md5sum)
  file=$cache/$pkg-$file[1,8].apk
  [[ -f $file ]] || hey.echo "  fetching ${url:t}"
  hey.fetch $file $url || { hey.error "$pkg: couldn't download $url"; return 1 }
  urls[$1]=$url apks[$1]=$file
}

function install {  # SPEC
  # Compared by checksum against what's on the device: I'd need aapt to learn
  # an APK's version.
  local theirs mine installer why pkg=${1%%|*}
  local -a by=()
  theirs=$(dev "f=\$(pm path $pkg | sed -n '1s/^package://p'); [ -n \"\$f\" ] && sha256sum \"\$f\"")
  installer=${${(M)${(f)"$(dev "pm list packages -i $pkg")"}:#package:$pkg *}##*installer=}
  [[ $pkg == $obtainium ]] || by=(-i $obtainium)
  mine=$(sha256sum <$apks[$1])
  if [[ ${theirs%% *} != ${mine%% *} ]]; then
    why=${theirs:+-> }
  elif [[ $by && $installer != $obtainium ]]; then
    why='Obtainium made the installer of '
  else
    return 0
  fi
  hey.echo -c green "  $why${urls[$1]:t}"
  [[ ${HEYDRYRUN:-} ]] && return
  local out
  root "cat >/data/local/tmp/hey.apk" <$apks[$1] \
    && out=$(dev "pm install -r $by /data/local/tmp/hey.apk 2>&1")
  dev "rm -f /data/local/tmp/hey.apk"
  # A downgrade or a foreign signature, mostly. Neither is mine to force.
  [[ $out == Success* ]] || { hey.error "  ${out:-couldn't send it}"; return 1 }
  changed=1
}

function allow {  # PACKAGE APPOP...
  local op
  installed $1 || return 0
  for op in ${@:2}; do
    [[ $(dev "appops get $1 $op") == *"$op: allow"* ]] && continue
    hey.echo -c green "  $1: $op"
    [[ ${HEYDRYRUN:-} ]] || dev "appops set --uid $1 $op allow" || fail "Couldn't allow it"
  done
}

function notify {  # PACKAGE
  # A runtime permission only since Android 13; before that there's no asking.
  (( sdk >= 33 )) && installed $1 || return 0
  [[ $(dev "dumpsys package $1") == *'POST_NOTIFICATIONS: granted=true'* ]] && return
  hey.echo -c green "  $1: POST_NOTIFICATIONS"
  [[ ${HEYDRYRUN:-} ]] || dev "pm grant $1 android.permission.POST_NOTIFICATIONS" \
    || fail "Couldn't grant it"
}

function owner {  # PACKAGE [GROUP]
  # Its uid, with the group everything under Android/data has (ext_data_rw).
  dev "stat -c %u:${2:-1078} /data/data/$1"
}

function write {  # PACKAGE FILE MODE [>>] < CONTENT
  local top=$data/$1 group=
  # In its private data only the dir under the top is mine to hand back: the
  # caches beside it have a group of their own.
  [[ $2 == $data/* ]] || top=/data/data/$1/${${2#/data/data/$1/}%%/*} group=%g
  # Whoever owns it writes it back out as it quits, over mine. Shot dead it
  # can't. And root's files are root's, which is no use to the app.
  dev "am force-stop $1"
  # -R: on a fresh install mkdir made every dir on the way down.
  root "mkdir -p ${2:h} && cat ${4:->}$2 && chown -R $(owner $1 $group) $top && chmod $3 $2" \
    || fail "Couldn't write it"
}

function byte {  # N
  printf "\\x$(printf %02x $1)"
}

function varint {  # N
  local n=$1
  while (( n > 127 )); do byte $(( n & 127 | 128 )); (( n >>= 7 )); done
  byte $n
}

function pref {  # KEY STRING
  # One entry of a Jetpack DataStore's PreferenceMap, which is protobuf: a
  # map<string, Value>, where Value's field 5 is a string. Appended to the
  # file it's a merge, protobuf letting the last of a map's duplicate keys
  # win. Lengths under 128 except the outer one, hence the one sum.
  local LC_ALL=C v=$(( 1 + ($#2 > 127 ? 2 : 1) + $#2 ))
  byte 10; varint $(( 2 + $#1 + 1 + (v > 127 ? 2 : 1) + v ))
  byte 10; varint $#1; print -rn -- $1
  byte 18; varint $v
  byte 42; varint $#2; print -rn -- $2
}

# The root sshd my handhelds get. `sshd-stage` leaves what belongs in $hey on a
# card in $stage/hey.

termux=https://packages.termux.dev/apt/termux-main
oled=/sys/class/enhance_color_class/enhance_color_device/enhance_color
# Retroid's runner feeds a script to a fresh shell a line at a time, so no
# variable, redirect or heredoc outlives its line. Hence one line, which runs
# the rest properly, from whichever card it's on.
launcher='for d in /mnt/media_rw/*/Download/hey; do /system/bin/sh $d/root-sshd.payload >$d/root-sshd.log 2>&1; done'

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
# Installed by `hey .android sync`: a root sshd on $port that takes my key and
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
# Installed by `hey .android sync`: airplane mode and the battery saver while
# the screen is off.
PATH=/system/bin
mine=/data/local/hey/airplane.mine
saver=/data/local/hey/saver.mine
since= bytes= slept=
# Nothing but builtins while the screen(s) are on, and frozen with everything
# else while the thing is suspended, so it costs nothing to leave running.
while sleep 5; do
  off=
  for f in /sys/class/backlight/*/bl_power; do
    read p 2>/dev/null <$f && [ "$off" != 0 ] && off=$p
  done
  # No such node is no way to tell on from off, and a screen I take for off
  # forever is airplane mode forever, sshd and all. So no watcher at all.
  [ -n "$off" ] || exit
  if [ "$off" = 0 ]; then
    since= slept=
    # Only what I turned on: either one set by hand is none of my business.
    # The markers outlive me, so my successor cleans up after a reboot.
    [ -f $mine ] && cmd connectivity airplane-mode disable && rm -f $mine
    [ -f $saver ] && cmd power set-mode 0 && rm -f $saver
    continue
  fi
  [ -n "$slept" ] && continue
  # `hey .android wakelock`'s lock, or an ssh session's own: I'm in here with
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
  if [ $((rx + tx - bytes)) -lt 1048576 ]; then
    # Once a nap, whatever comes of it. Each on its own: one I find already
    # on gets no marker, and so stays on when the screen does.
    slept=1
    [ "$(settings get global airplane_mode_on)" = 0 ] && cmd connectivity airplane-mode enable && touch $mine
    # Refused on the charger, where the marker has nothing to undo.
    [ "$(settings get global low_power)" = 1 ] || { cmd power set-mode 1 && touch $saver; }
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

function icons-stage {
  # The pack as Cocoon wants it is a dir per platform, each with the same
  # three file names in it: no use to a file picker that shows me names. So
  # flat, by platform, in $stage/icons: the icons, and heroes/ and logos/.
  # Not beside the other zips in $cache, or the Turnip step sweeps it out.
  local zip=$cache/icons/$icons.zip src=$stage/pack/assets/smart_folders/$icons/smart_folders
  local kind dir f
  local -A where=( icon . hero heroes logo logos )
  hey.requires unzip
  hey.fetch $zip $silk/assets/$icons/download || return
  rm -rf $stage/pack $stage/icons
  unzip -q $zip -d $stage/pack || return
  for kind dir in ${(kv)where}; do
    mkdir -p $stage/icons/$dir
    for f in $src/by_platform/*/$kind.png(N); do
      cp $f $stage/icons/$dir/${f:h:t}.png || return
    done
  done
  # The one that isn't a platform's.
  cp $src/favorites/icon.png $stage/icons/favorites-icon.png 2>/dev/null
  local -a got=( $stage/icons/*.png(N) )
  (( $#got )) || { hey.error "  No icons where the pack had them; layout changed?"; return 1 }
}

function track {
  # Obtainium keeps one json per app here and rereads the lot whenever it
  # comes to the front, so a file of mine is an app it tracks. Its import
  # dialog would do the same, at a tap per batch.
  local tracked=$data/$obtainium/files/app_data
  # The pack's once each: one it doesn't track after that is as likely one I
  # deleted, or one it has renamed to the package it turned out to be, and
  # I'd be adding it back every run. The table's it gets back regardless:
  # those I asked for by name, and to be rid of one I take its row out.
  local offered=/data/local/hey/offered
  local spec entry pkg where ref filter pre
  local -a was=( ${(f)"$(dev "cat $offered 2>/dev/null")"} ) skip=()
  local -a now=( ${${(f)"$(dev "ls $tracked 2>/dev/null")"}%.json} )
  local -a have=( $now $was )
  have=( ${(u)have} )
  # What it tracks by any other hand counts as offered too, or the first one
  # of those I delete is back by the next run.
  (( $#have == $#was )) || [[ ${HEYDRYRUN:-} ]] || print -rl -- $have | root "cat >$offered" \
    || fail "Couldn't note what it tracks"
  : >$stage/mine.jsonl
  for spec in $apps; do
    fields $spec
    # Every row, the other model's too, or the pack offers here what I've
    # kept to there.
    skip+=( $pkg )
    [[ $ref == */* ]] || skip+=( $ref )
    (( $mine[(Ie)$spec] && $+entries[$spec] )) || continue
    # Under either id: a pack imported by hand has RetroArch as a number.
    (( $now[(Ie)$pkg] || $now[(Ie)${ref:-$pkg}] )) || print -r -- $entries[$spec] >>$stage/mine.jsonl
  done
  if (( $#clear )); then
    # Installed under whatever id, or a row of this model's. An empty list of
    # packages is pm not answering, and no reason to forget the lot.
    local -a keep=( ${${(f)"$(dev "pm list packages")"}#package:} )
    (( $#keep )) || { fail "Couldn't list what's installed"; return }
    for spec in $mine; do
      fields $spec
      keep+=( $pkg $ref )
    done
    local -a gone=( ${now:|keep} )
    if (( $#gone )); then
      for entry in $gone; do hey.echo -c green "  forgets $entry"; done
      if [[ ! ${HEYDRYRUN:-} ]]; then
        local -a files=( $^gone.json )
        # Or it writes them back out from memory.
        dev "am force-stop $obtainium"
        dev "cd $tracked && rm -f $files" && changed=1 || fail "Couldn't clear them"
      fi
    fi
  fi
  # ID<tab>ENTRY. Not the pack's under --clear: offered only to be forgotten
  # by the next one is no offer.
  local -a new=( ${(f)"$(jq -r --slurpfile mine $stage/mine.jsonl --argjson sweep $(( ! $#clear )) '
      $mine[], (select($sweep == 1) | .[] | select(.categories | index("Emulator"))
                | select(.id as $id | $ARGS.positional | index($id) | not))
      | "\(.id)\t\(tojson)"' \
    $stage/catalog.json --args $skip $have)"} )
  if (( $#new )); then
    hey.echo -c green "  $#new app(s) to track"
    if [[ ! ${HEYDRYRUN:-} ]]; then
      # tar, to send the lot down one pipe; it rewrites these files, so
      # they have to be its own.
      local -a ids=( ${new%%$'\t'*} )
      rm -rf $stage/track && mkdir $stage/track
      for entry in $new; do print -r -- ${entry#*$'\t'} >$stage/track/${entry%%$'\t'*}.json; done
      dev "am force-stop $obtainium"
      tar c -C $stage/track . | root "mkdir -p $tracked && tar x -o -C $tracked \
          && chown -R $(owner $obtainium) $data/$obtainium && chmod 660 $tracked/*.json \
          && printf '%s\n' $ids >>$offered" \
        && changed=1 || fail "Couldn't write them"
    fi
  fi
  # Or every check asks GitHub about all seventy of them, uninstalled or not,
  # on an allowance of sixty an hour.
  local xml=/data/data/$obtainium/shared_prefs/FlutterSharedPreferences.xml
  local only='<boolean name="flutter.onlyCheckInstalledOrTrackOnlyApps" value="true" />'
  local old
  old=$(dev "cat $xml 2>/dev/null")
  if [[ $old != *$only* ]]; then
    hey.echo -c green "  only checks what's installed"
    if [[ ! ${HEYDRYRUN:-} ]]; then
      # No file before its first launch, and Android's way of writing an
      # empty one has no </map> to put anything in front of.
      old=${${old:-<map />}/<map \/>/$'<map>\n</map>'}
      local -a lines=( ${(f)old} )
      lines=( ${lines:#*flutter.onlyCheckInstalledOrTrackOnlyApps*} )
      lines[${lines[(ie)</map>]}]=( "    $only" '</map>' )
      print -rl -- $lines | write $obtainium $xml 660
    fi
  fi
  # Has it notice what I installed behind its back, and what there is to.
  [[ $changed ]] && dev "am start -a android.intent.action.VIEW -d obtainium://refresh" >/dev/null
}

port=22  # what the root sshd listens on, and my ssh config expects of these
zparseopts -D -F -- -clear=clear || exit 1
(( $# )) || hey.abort "No card or host given"
[[ -f $pubkey ]] || hey.abort "No $pubkey for the handheld to let in"

hey.requires curl jq ssh tar

stage=$(mktemp -d) || exit 1
trap 'rm -rf $stage' EXIT
mkdir -p $cache

# Both looked over before anything's fetched: a typo shouldn't cost me the
# wait to hear of it.
local -a mounts=() hosts=()
for target in "${@%/}"; do
  [[ -d $target ]] || { hosts+=( $target ); continue }
  # Only something mounted: a typo'd path shouldn't end with a sshd in my
  # home directory.
  mountpoint -q $target || hey.abort "$target isn't a mounted card"
  mounts+=( $target )
done
for host in $hosts; do
  # The uid, not the name: Termux's sshd lets anyone in as "root".
  [[ $(dev 'id -u' 2>/dev/null) == 0 ]] || hey.abort \
    "No root sshd on $host. Run $hey/root-sshd.sh off its SD card: Settings > Handheld" \
    "Settings > Advanced > Run script as root. A card without one gets it from" \
    "\`hey .android sync CARD\`."
done

hey.echo -c blue "# Fetching the root sshd"
sshd-stage || hey.abort "Couldn't put the sshd bundle together"
local -a sshd=( $stage/hey/*(:t) )

for target in $mounts; do
  echo
  hey.echo -c blue "# Preparing $target"
  for f in $sshd; do
    cmp -s $stage/hey/$f $target/$hey/$f && continue
    hey.echo -c green "  $hey/$f"
    [[ ${HEYDRYRUN:-} ]] || { mkdir -p $target/$hey && cp $stage/hey/$f $target/$hey/$f } || hey.abort "Couldn't write it"
  done
  for dir in Bios Roms; do
    [[ -d $target/$dir ]] && continue
    hey.echo -c green "  $dir/"
    [[ ${HEYDRYRUN:-} ]] || mkdir $target/$dir
  done
  [[ ${HEYDRYRUN:-} ]] || sync
  hey.echo "Put it in the handheld, then: Settings > Handheld Settings > Advanced > Run script" \
    "as root > $hey/root-sshd.sh on the card. After that it's \`hey .android sync HOST\`."
done
(( $#hosts )) || exit 0

hey.echo -c blue "# Fetching the Emulation Pack"
# Since v9 the pack is an asset of its releases, named for the version, so
# there's no URL for the latest without asking which that is. Its source is a
# file per app; main's tarball is all of them for one request the API never
# hears of.
file=$(releases $pack) \
  && url=$(jq -er 'first(.[] | select(.draft or .prerelease | not) | .assets[]
                         | select(.name | test("\\.json$")) | .browser_download_url)' $file) \
  && hey.fetch $cache/pack.json $url \
  && hey.fetch -m 15 $cache/pack.tar.gz https://codeload.github.com/$pack/tar.gz/main \
  && mkdir $stage/apps \
  && tar xz -f $cache/pack.tar.gz -C $stage/apps --strip-components=3 --wildcards '*/src/apps/*.json' \
  || hey.abort "Couldn't download the pack"
# The pack, and what only its source lists, which is the app with every
# default left out and additionalSettings yet to be flattened to the string
# Obtainium wants.
jq -s '.[0].apps as $pack
       | $pack + [.[1:][] | select(.id as $id | all($pack[]; .id != $id)) | del(.meta)
                  | .preferredApkIndex //= 0
                  | .additionalSettings |= ({autoApkFilterByArch: true} + . | tojson)]' \
     $cache/pack.json $stage/apps/*.json >$stage/catalog.json \
  || hey.abort "Couldn't read the pack; layout changed?"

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
    fail "No SD card in it, and that's where everything goes"
    continue
  fi
  # The card as root sees it, without the FUSE in between.
  card=/mnt/media_rw/$sd
  sd=/storage/$sd
  for dir in Bios Roms; do
    dev "test -d $card/$dir" && continue
    hey.echo -c green "  $sd/$dir"
    [[ ${HEYDRYRUN:-} ]] || dev "mkdir -p $card/$dir" || fail "Couldn't create it"
  done

  # Kept current, for the next boot: a new key of mine, a newer sshd, or a
  # new idea of what the script should do.
  hey.echo "Root sshd script"
  theirs=$(dev "cd $card/$hey 2>/dev/null && sha256sum $sshd 2>/dev/null")
  ours=$(cd $stage/hey && sha256sum $sshd)
  if [[ $theirs != $ours ]]; then
    hey.echo -c green "  $sd/$hey"
    [[ ${HEYDRYRUN:-} ]] || tar ch -C $stage/hey $sshd \
      | root "mkdir -p $card/$hey && tar x -o -C $card/$hey" || fail "Couldn't write it"
  fi

  local -a mine=()
  for spec in $apps; do
    fields $spec
    [[ $model == $~where ]] || continue
    mine+=( $spec )
    resolve $spec || { failed=1; continue }
    (( $installs[(Ie)$pkg] )) || continue
    hey.echo $pkg
    fetch $spec && install $spec || failed=1
  done

  if [[ $model == *Duo* ]]; then
    hey.echo "Turnip driver"
    url=
    file=$(releases $turnip) \
      && url=$(jq -er 'first(.[] | select(.draft or .prerelease | not) | .assets[]
                             | select(.name | test("\\.zip$"; "i")) | .browser_download_url)' $file)
    drivers=$card/Download/drivers
    zip=$cache/${url:t}
    if [[ ! $url ]]; then
      fail "Couldn't find its latest release"
    elif ! dev "test -f $drivers/${url:t}"; then
      hey.echo -c green "  $sd/Download/drivers/${url:t}"
      # Whole or not at all: an emulator handed half a zip won't say which half.
      [[ ${HEYDRYRUN:-} ]] || { hey.fetch $zip $url && rm -f $cache/*.zip(Ne:'[[ $REPLY != $zip ]]':) \
        && root "mkdir -p $drivers && cat >$drivers/.part && mv $drivers/.part $drivers/${url:t}" <$zip } \
        || fail "Couldn't put it there"
    fi
  fi

  # Running is all there is to enabling it: replacing the stock assistant is
  # its default, and it grants itself the rest through Retroid's root binder.
  # It starts itself at boot, but not before its first launch. Only when it
  # isn't running at all, so one I've switched off in its settings stays off.
  if [[ $model == *Duo* ]]; then
    hey.echo "Dual Screen Assistant"
    if installed $bdsa && [[ $(dev "dumpsys activity services $bdsa") != *ServiceRecord* ]]; then
      hey.echo -c green "  starts $bdsa"
      [[ ${HEYDRYRUN:-} ]] || dev "am start-foreground-service -n $bdsa/.service.AssistantForegroundService" >/dev/null \
        || fail "Couldn't start it"
    fi
  fi

  # Only if the folder's missing, never brought up to date: what's in it is
  # mine to rename and throw out, and Argosy's tiles point at the files.
  hey.echo "Icons"
  dest=$card/Download/icons
  if ! dev "test -d $dest"; then
    hey.echo -c green "  $sd/Download/icons"
    # Whole or not at all, or half a pack passes for one ever after.
    [[ ${HEYDRYRUN:-} ]] || { icons-stage && tar c -C $stage/icons . \
      | root "rm -rf $dest.part && mkdir -p $dest.part && tar x -o -C $dest.part && mv $dest.part $dest" } \
      || fail "Couldn't put them there"
  fi

  # Without these its background updates are a notification I have to tap.
  hey.echo "Permissions"
  allow $obtainium REQUEST_INSTALL_PACKAGES
  notify $obtainium
  if installed $obtainium && [[ $(dev "dumpsys deviceidle whitelist") != *,$obtainium,* ]]; then
    hey.echo -c green "  $obtainium: exempt from battery optimisation"
    [[ ${HEYDRYRUN:-} ]] || dev "dumpsys deviceidle whitelist +$obtainium" >/dev/null || fail "Couldn't exempt it"
  fi
  # RetroArch (once I've installed it) and Argosy read plain paths, which off
  # their own turf takes all-files access. Argosy's setup won't finish without
  # the other two.
  allow $retroarch MANAGE_EXTERNAL_STORAGE
  allow $argosy MANAGE_EXTERNAL_STORAGE GET_USAGE_STATS
  notify $argosy

  # Handheld Settings keeps its switches among Android's own and watches them,
  # so a put there is the switch flicked, sysfs and all. Packages it already
  # spares stay spared.
  hey.echo "Settings"
  local -a sys=( ${(f)"$(dev "for n in system secure; do settings list \$n | sed \"s/^/\$n /\"; done")"} )
  local -a spared=( ${(s:,:)${${(M)sys:#system auto_clean_ignored_packages=*}#*=}} $obtainium $argosy )
  # Its helper would only raise it from the dead again, five minutes later.
  [[ $model == *Duo* ]] && spared+=( $bdsa )
  for space key value in \
      system percent_80_charge_limit 1 \
      system charging_limit_power_limit 1 \
      system auto_clean_processes 1 \
      system auto_clean_processes_delay 5 \
      system auto_clean_ignored_packages ${(j:,:)${(u)spared}} \
      system screen_off_timeout 120000 \
      secure screensaver_enabled 0 \
      system is_show_floatingIcon 0; do
    (( $sys[(Ie)$space $key=$value] )) && continue
    hey.echo -c green "  $key = $value"
    [[ ${HEYDRYRUN:-} ]] || dev "settings put $space $key $value" || fail "Couldn't set it"
  done
  # The ones that aren't a put: as settings they'd wait for the next boot.
  for what get want set in \
      "dark theme" "cmd uimode night" "*yes" "cmd uimode night yes" \
      "location off" "cmd location is-location-enabled" false "cmd location set-location-enabled false"; do
    [[ $(dev $get) == $~want ]] && continue
    hey.echo -c green "  $what"
    [[ ${HEYDRYRUN:-} ]] || dev $set >/dev/null || fail "Couldn't set it"
  done

  # Only once each is installed: its uid is who the files have to belong to,
  # and dirs I'd have made for nobody would be root's.
  hey.echo "Obtainium"
  installed $obtainium && track

  hey.echo "RetroArch"
  if installed $retroarch; then
    cfg=$data/$retroarch/files/retroarch.cfg
    old=$(dev "cat $cfg 2>/dev/null")
    local -a lines=( ${(f)old} ) want=(
      system_directory $sd/Bios
      rgui_browser_directory $sd/Roms
    )
    # (i) is one past the end when there's no such line, which appends.
    for key value in "$want[@]"; do lines[${lines[(i)$key = *]}]="$key = \"$value\""; done
    if [[ ${(F)lines} != $old ]]; then
      hey.echo -c green "  ${cfg#$data/}"
      [[ ${HEYDRYRUN:-} ]] || print -rl -- $lines | write $retroarch $cfg 660
    fi
  fi

  # Its settings are a DataStore in its private data. The address alone is a
  # field filled in on its sign-in screen; it takes a token too before Argosy
  # calls itself signed in.
  hey.echo "Argosy"
  prefs=/data/data/$argosy/files/datastore
  if installed $argosy && ! dev "grep -aqs romm_url $prefs/*.preferences_pb"; then
    hey.echo -c green "  romm_url = $romm"
    [[ ${HEYDRYRUN:-} ]] || pref romm_url $romm | write $argosy $prefs/settings.preferences_pb 600 '>>'
  fi
done

# What I no longer install, and yesterday's build of what I do.
[[ $failed || ${HEYDRYRUN:-} ]] || rm -f $cache/*.apk(Ne:'(( ! ${${(v)apks}[(Ie)$REPLY]} ))':)
[[ ! $failed ]]
