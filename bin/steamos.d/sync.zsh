#!/usr/bin/env zsh
# Set up my SteamOS boxes with Decky Loader, its plugins, EmuDeck, ES-DE, RommDeck, Recomp Launcher, Eden and Moonlight.
#
# SYNOPSIS:
#   hey .steamos sync HOST...
#
# DESCRIPTION:
#   HOST is a Steam Deck or Steam Machine that's on the network with its sshd
#   running, which is the part to do by hand (see SETUP). Safe to re-run:
#   every step looks at the device first and only acts on what differs, so a
#   second run changes nothing and says so by saying nothing in green.
#
#   1. Adds my public key to deck's authorized_keys, then has sshd take keys
#      and nothing else, by way of a drop-in in /etc/ssh/sshd_config.d.
#
#      Only once a login with a key has been seen to work, and undone if
#      sshd -t objects.
#
#   2. Installs Decky Loader, with its own installer, and the plugins in the
#      table below, from Decky's store or a GitHub release.
#
#      Each only where it's missing, like everything else installed here bar
#      Eden, since each updates itself from then on.
#
#   3. Installs EmuDeck's AppImage, ES-DE's and Recomp Launcher's in
#      ~/Applications, and RommDeck, by its own installer, background service
#      included.
#
#   4. Keeps Eden's nightly at the latest: the PGO build for whichever CPU the
#      device has, at ~/Applications/Eden.AppImage, which is where EmuDeck
#      keeps its own and so where its launchers look.
#
#   5. Installs Moonlight, as a flatpak of deck's own, and pairs it with this
#      machine's Sunshine, under the device's short name (which is what
#      modules.games.sunshine.clients goes by), unless it's paired already or
#      there's no Sunshine here.
#
#      No PIN to carry across: Moonlight is started headless with one I made
#      up, and Sunshine is given the same over its web API. A Sunshine that
#      wasn't running is started for it and stopped again. Asks for the web
#      UI's password.
#
#   6. On a Steam Machine, being the one under the TV: installs Firefox and
#      Jellyfin (flatpaks, like Moonlight), and Decky Sunshine, a plugin that
#      installs Sunshine itself and switches it on and off from the Quick
#      Access Menu. That one is told to have gamescope composite for as long
#      as Sunshine is on, or what gets streamed is a black screen whenever
#      Steam has an overlay up.
#
#   7. Adds ES-DE, RommDeck, Recomp Launcher and Moonlight to Steam, artwork
#      and all, unless Steam has one by that name already. That's `hey .steamos shortcut`, over Steam's CEF
#      debugger, which Decky's installer switches on and a restart of Steam
#      brings up; until then the shortcuts wait for the next run.
#
#      A Steam Machine also gets Jellyfin, Firefox, and Firefox as a kiosk for
#      each of Netflix, YouTube and Flixtor. Their artwork, like Moonlight's,
#      is SteamGridDB's, fetched by URL, no account needed.
#
#   8. Makes the certificate KRDP serves, which is all `hey .steamos drive`
#      needs set up: it starts and stops the server itself.
#
#   9. Does as root, in one go, what the steps above left for it: Decky, its
#      plugins and sshd's drop-in.
#
#      Asks for deck's sudo password, only on a device with something to do
#      as root, which a second run has not. It goes to that device's sudo
#      over ssh's stdin and no further.
#
#   Not handled: EmuDeck's setup is a wizard, in Desktop Mode. RommDeck's
#   first launch pairs it with RomM. A freshly installed Decky shows up after
#   Steam restarts. Decky Sunshine pairs with a Moonlight from its own panel.
#
#   GitHub allows 60 unauthenticated API requests an hour and a run spends at
#   most three. $GITHUB_TOKEN, if set, lifts that.
#
# SETUP:
#   On the device, once. There's nothing to install: SteamOS ships OpenSSH,
#   switched off, and deck with no password to log in (or sudo) with.
#
#   1. Switch to Desktop Mode (Steam button > Power > Switch to Desktop) and
#      open Konsole.
#
#   2. Give deck a password:
#
#        passwd
#
#   3. Start sshd, now and on every boot:
#
#        sudo systemctl enable --now sshd
#
#   4. From here: `hey .steamos sync HOST`
#
# ARGUMENTS:
#   * HOST @hosts

pubkey=${XDG_CONFIG_HOME:-$HOME/.config}/ssh/id_ed25519.pub
cache=${XDG_CACHE_HOME:-$HOME/.cache}/hey/steamos
decky=https://github.com/SteamDeckHomebrew/decky-installer/releases/latest/download/install_release.sh
store=https://plugins.deckbrew.xyz/plugins
store_cdn=https://cdn.tzatzikiweeb.moe/file/steam-deck-homebrew/versions
esde=https://updates.es-de.org/latest_release.json
emudeck_art=https://cdn.jsdelivr.net/gh/EmuDeck/emulator-artwork@main
recomp_art=https://cdn.jsdelivr.net/gh/elripalda/RecompLauncher@main/src-tauri
eden=https://git.eden-emu.dev/api/v1/repos/eden-ci/nightly/releases
moonlight=com.moonlight_stream.Moonlight
firefox=org.mozilla.firefox
jellyfin=org.jellyfin.JellyfinDesktop
sgdb=https://cdn2.steamgriddb.com
icons=.local/share/hey/steam  # on the device: Steam takes an icon by path or not at all
flathub=https://dl.flathub.org/repo/flathub.flatpakrepo
moonlight_conf='.var/app/com.moonlight_stream.Moonlight/config/Moonlight Game Streaming Project/Moonlight.conf'
sunshine=https://localhost:47990  # its web UI, one port up from the one it streams on
sunshine_state=${XDG_CONFIG_HOME:-$HOME/.config}/sunshine/sunshine_state.json
krdp=.local/share/krdpserver/krdp  # where its own settings page would put them
sshd_conf=/etc/ssh/sshd_config.d/00-hey.conf
# keyboard-interactive is PAM asking for the password under another name.
sshd_want=$'PubkeyAuthentication yes\nPasswordAuthentication no\nKbdInteractiveAuthentication no'

# name|OWNER/REPO|nightly
#
# Name: what its plugin.json calls it, which is what the store lists it under
#   and how I tell it's installed.
# Repo: nothing if it's in Decky's store; otherwise the GitHub project whose
#   releases carry the one zip.
# Nightly: anything, for a repo whose stable release is not the one I want.
#
# Not for a plugin with remote_binary in its package.json: Decky downloads
# those at install, and I'm not Decky.
local -a plugins=(
  'ProtonDB Badges'
  # The store's copy is a major version behind, and then some.
  'Deck Shelves|santojon/Deck-Shelves'
)
# And on a Steam Machine. Not Sunshine's flatpak by my own hand: it can't read
# KMS, which is all there is to read in Gaming Mode, short of the setuid bwrap
# this plugin gives it.
local -a tv_plugins=(
  # Its store copy and its last stable are both a year old, and predate
  # Sunshine growing a Qt tray that aborts the process where there's no X to
  # put it in -- which, in Gaming Mode, is everywhere. The nightlies start it
  # with QT_QPA_PLATFORM=offscreen and live.
  'Decky Sunshine|s0t7x/decky-sunshine|nightly'
)

# name|exe|options|art
#
# Name: what Steam calls it, and how I tell it's there.
# Options: what Steam puts after the exe.
# Art: the command that fetches it (see below).
local -a shortcuts=(
  'RommDeck|/home/deck/.local/share/rommdeck/rommdeck||device-art .local/share/rommdeck/steam-art'
  # EmuDeck's name for it, so that I take its wizard's for mine. Not the other
  # way round: its own check for one reads keys Steam has since recapitalised,
  # and every run of its setup adds another.
  'EmulationStationDE|/home/deck/Applications/ES-DE.AppImage||emudeck-art es-de'
  # Name, flag and art are what its own "add to Steam" would use, so that it
  # takes mine for its own and doesn't add a second.
  'RecompLauncher|/home/deck/Applications/RecompLauncher.AppImage|--bigpicture|recomp-art'
  "Moonlight|/usr/bin/flatpak|run $moonlight|sgdb-art Moonlight"
)
# And on a Steam Machine. Four of the five are one browser with nowhere else
# to go.
kiosk="run $firefox -kiosk"
local -a tv_shortcuts=(
  "Jellyfin|/usr/bin/flatpak|run $jellyfin --fullscreen|sgdb-art Jellyfin"
  "Netflix|/usr/bin/flatpak|$kiosk https://netflix.com|sgdb-art Netflix"
  "YouTube|/usr/bin/flatpak|$kiosk https://www.youtube.com/|sgdb-art YouTube"
  "Flixtor|/usr/bin/flatpak|$kiosk https://flixtor.to/|sgdb-art Flixtor"
  "Firefox|/usr/bin/flatpak|$kiosk https://duckduckgo.com/|sgdb-art Firefox"
)

# What sgdb-art fetches for each: its capsule, wide, hero and logo, then its
# icon, for the ones whose icon came from there too.
local -A sgdb_art=(
  Moonlight '
    grid/f889df2ceaf961ecb1154942eb98fe4d.png
    grid/2db1b3020afcc610cc443614e7bf3bd8.png
    hero/bae3f06f361ff66aece8d061505c54ae.png
    logo/64d532818f5a11ed28dfc6a1a7128060.png
    icon/eab4d8e270ac1c39d4480c835ab0b4de.png
  '
  Jellyfin '
    grid/9aa2287a970217506aa0d447c4f058e8.png
    grid/717a3aabd77351296bbf24f7274a4d6e.png
    hero/e1efa7a270fa6a62d089dddc37fb5d18.png
    logo/c84389bbba219be3e13b80f9376a0db7.png
  '
  Netflix '
    grid/bf533d20df4f37675198221e1278e99c.png
    grid/093b60fd0557804c8ba0cbf1453da22f.png
    hero/d810302a6bb9bc97e7c9662b90a634a9.png
    logo/3228e45f6dfff8d084747d7a062e2c62.png
  '
  YouTube '
    grid/b4c77e5ea1c199ea6a3e78f366287262.png
    grid/97235cb7ac546a065251c32ea1d26668.png
    hero/5a1434df03dd6a92adda40a337914256.png
    logo/9270ed65887df039e9270acf3e6d083a.png
    icon/3bb39baf42957397d3fae8e0e66b6554.png
  '
  Flixtor '
    grid/f4f16ff2827ff1dbe9787728c056d3f0.png
    grid/444e294030f4f5658e2b912fad327c9e.png
    hero/c3101780f81c15ad09ad901e98c68fc4.png
    logo/7a51f79b741a0d8c76dfaa7903799579.png
  '
  Firefox '
    grid/4529f985441a035ae4a107b8862ba4dd.png
    grid/9384fe92aef7ea0128be2c916ed07cea.png
    hero/a318166b8539611449bf21ddc297a783.png
    logo/fffaee1d19b93f046ff12095b5c56685.png
    icon/080f43a3371b1354a238d626779f4175.png
  '
)

function deck {  # COMMAND < STDIN
  # One connection for the lot. No BatchMode: on a device that hasn't my key
  # yet, the first of these is where ssh asks for the password.
  hey.ssh $stage -o User=deck $host "$*"
}

function dev {  # COMMAND
  # ssh eats stdin, loops' included, unless it's given its own.
  deck "$@" </dev/null
}

function root {  # SCRIPT
  # The script rides in on stdin behind the password, hence the eval: sudo
  # takes its line, cat takes the rest, and nothing the script runs can
  # mistake what's left for its own input.
  local run="bash -c 'eval \"\$(cat)\"'"
  if dev 'sudo -n true' 2>/dev/null; then
    deck "sudo $run" <<<$1
    return
  fi
  until [[ $pass ]] && print -r -- $pass | deck "sudo -S -k -p '' true" 2>/dev/null; do
    pass=
    hey.ask pass "deck's sudo password on $host (empty to skip)" -s
    [[ $pass ]] || return 1
  done
  # -k, so sudo always reads that first line. One it had no use for would be
  # the script's first command.
  print -r -- $pass$'\n'$1 | deck "sudo -S -k -p '' $run"
}

function cached {  # NAME URL
  # Kept a quarter of an hour, so doing the two boxes one after the other (or
  # the same one twice) doesn't eat GitHub's hourly allowance.
  hey.fetch -m 15 $cache/$1.json $2 && print -r -- $cache/$1.json
}

# Each of these prints "URL SHA256", the latter empty where nobody published one.

function store-zip {  # NAME
  local file
  file=$(cached store $store) || return
  jq -er --arg name $1 --arg cdn $store_cdn '
    .[] | select(.name == $name) | .versions | max_by(.created) | "\($cdn)/\(.hash).zip \(.hash)"' $file
}

function github-asset {  # OWNER/REPO REGEX [ANY]
  local file any=false
  [[ $3 ]] && any=true
  file=$(cached ${1:l:gs,/,_,} "https://api.github.com/repos/$1/releases?per_page=30") || return
  # Its newest stable release, or its newest anything if it has yet to make one
  # -- or, with a third argument, its newest full stop, for a project whose
  # stable release has gone stale while it kept shipping prereleases.
  #
  # Sorted by date: GitHub orders these by the tag's commit, not the release,
  # so two cut from the same commit come back in neither's order.
  jq -er --arg re $2 --argjson any $any '
    [.[] | select(.draft | not)] | sort_by(.published_at) | reverse
    | if $any then . else (map(select(.prerelease | not)) | select(length > 0)) // . end
    | first(.[].assets[] | select(.name | test($re)))
    | "\(.browser_download_url) \(.digest // "" | ltrimstr("sha256:"))"' $file
}

function eden-nightly {  # BUILD
  # A Forgejo release with no assets: the builds are links in its notes. The
  # tag stands in for a checksum, there being none of those either.
  local file
  file=$(cached eden "$eden?limit=1") || return
  jq -er --arg build $1 '
    .[0] | (.body | match("https://[^)\\s]+-\($build)\\.AppImage").string) + " " + .tag_name' $file
}

function esde-release {  # PACKAGE
  local file
  file=$(cached es-de $esde) || return
  jq -er --arg name $1 '.stable.packages[] | select(.name == $name) | "\(.url) \(.md5)"' $file
}

function download {  # DEST URL [SUM]
  # The device does its own fetching: it has curl, and these are a couple of
  # hundred MB apiece that needn't cross my wifi twice. A sum 32 long is an
  # md5, which is all ES-DE publishes.
  local sum=sha256sum
  (( $#3 == 32 )) && sum=md5sum
  dev "mkdir -p ${1:h} && curl -fsSL -o $1.part '$2' \
    ${3:+&& echo '$3  $1.part' | $sum -c --status} && chmod +x $1.part && mv -f $1.part $1"
}

function flatpak-app {  # ID
  # --user: no root, and it's where EmuDeck puts its own. False if there was
  # nothing to do.
  dev "flatpak info $1 >/dev/null 2>&1" && return 1
  hey.echo -c green "  $1"
  [[ ${HEYDRYRUN:-} ]] || dev "flatpak remote-add --user --if-not-exists flathub $flathub \
      && flatpak install --user --noninteractive flathub $1 >/dev/null" \
    || { hey.error "  Couldn't install it"; failed=1 }
  return 0
}

# Each of these fills DIR with a capsule, wide, hero and logo, named the way
# `hey .steamos shortcut` looks for them, and an icon if there's one to be had.

function device-art {  # FOLDER DIR
  # What the app brought along, which RommDeck's happens to name the same.
  dev "tar -cC $1 ." | tar -xC $2
}

function emudeck-art {  # ID DIR
  # What EmuDeck's own wizard would use, under its names for them. Its ico
  # is a png.
  local kind as
  for kind as in portrait capsule.png banner wide.png hero hero.png logo logo.png ico icon.png; do
    curl -fsSL -o $2/$as $emudeck_art/$1/$1_$kind.png || return
  done
}

function recomp-art {  # DIR
  # What the launcher has compiled into it for the same purpose.
  local file as
  for file as in steam-art/poster.jpg capsule.jpg steam-art/header.jpg wide.jpg steam-art/hero.jpg hero.jpg \
      steam-art/logo.png logo.png icons/icon.png icon.png; do
    curl -fsSL -o $1/$as $recomp_art/$file || return
  done
}

function sgdb-art {  # NAME DIR
  # The ones I'd picked by hand on the first Steam Machine, in the table below.
  local -a kinds=( capsule wide hero logo icon ) files=( ${=sgdb_art[$1]} )
  local i
  for i in {1..$#files}; do
    curl -fsSL -o $2/$kinds[i].${files[i]:e} $sgdb/$files[i] || return
  done
}

function to-steam {  # NAME EXE OPTIONS ART...
  local dir=$stage/art/$1 icon
  mkdir -p $dir && $@[4,-1] $dir || return
  icon=( $dir/icon.*(N) )
  if [[ $icon ]]; then
    deck "mkdir -p $icons && cat >${(qq)icons}/${(qq)1}.${icon:e}" <$icon || return
    icon=/home/deck/$icons/$1.${icon:e}
  fi
  hey .steamos shortcut deck@$host $1 $2 ${3:+-l} ${3:+$3} -a $dir ${icon:+-i} ${icon:+$icon} >/dev/null
}

function sunshine {  # PATH [CURL_ARGS...]
  # The password by stdin rather than argv, in a config file's quoting.
  local auth=$sun_user:$sun_pass
  auth=${${auth//\\/\\\\}//\"/\\\"}
  print -r -- "user = \"$auth\"" | curl -fsSk -K - "${@:2}" $sunshine$1
}

function ask-plugin {  # PLUGIN METHOD [JSON_ARG...]
  # A plugin's settings file is root's, and it writes the lot back from memory
  # over anything I put there. So the plugin is asked, the way its own panel
  # asks: through the running Decky, over Steam's CEF debugger. Answers in
  # JSON, or not at all where there's no debugger or no such plugin loaded.
  local -a call=( '"loader/call_plugin_method"' ${(qqq)1} ${(qqq)2} $@[3,-1] )
  TO=deck@$host JS="DeckyBackend.call(${(j:, :)call})" janet -e '
    (import hey/steamos) (import spork/json)
    (print (json/encode (steamos/cdp-eval (os/getenv "TO") (os/getenv "JS"))))'
}

function paired {  # ME
  # Moonlight lists every host it has so much as seen. The ones it's paired
  # with are the ones whose certificate it kept. By stdin, to spare the
  # backslashes a trip through two shells.
  deck "awk -v name=$HOST -v addr=$1 -f /dev/stdin ${(qq)moonlight_conf} 2>/dev/null" <<'EOF'
BEGIN { FS = "[\\\\=]" }
($2 == "hostname" && $3 == name) || ($2 == "manualaddress" && $3 == addr) { seen[$1] }
$2 == "srvcert" && $0 !~ /ByteArray\(\)$/ { kept[$1] }
END { for (i in seen) if (i in kept) exit 0; exit 1 }
EOF
}

function pair {  # ME NAME
  local pin=$(( RANDOM % 9000 + 1000 )) addr id job started= ok=
  if ! systemctl --user is-active -q sunshine; then
    systemctl --user start sunshine || { hey.error "  Couldn't start Sunshine"; return 1 }
    started=1
  fi
  {
    # A 401 is an answer too.
    repeat 20; do curl -sk -o /dev/null $sunshine && break; sleep 0.5; done
    [[ $sun_user ]] || sun_user=$(jq -r '.username // empty' $sunshine_state 2>/dev/null)
    [[ $sun_user ]] || hey.ask sun_user "Sunshine's web UI username (empty to skip)"
    [[ $sun_user && ! $sun_pass ]] && hey.ask sun_pass "Sunshine's web UI password for $sun_user (empty to skip)" -s
    [[ $sun_pass ]] || return 1
    sunshine /api/pin >/dev/null 2>&1 \
      || { hey.error "  Sunshine won't take that password"; sun_pass=; return 1 }
    # It sits there until Sunshine has heard the PIN from me, then quits.
    dev "QT_QPA_PLATFORM=offscreen flatpak run $moonlight pair $1 --pin $pin >/dev/null 2>&1" &
    job=$!
    addr=$(dev 'set -- $SSH_CONNECTION; echo $3')
    repeat 20; do
      # The one from this device, or failing that the only one there is. A
      # stranger's would want a PIN I didn't give it.
      id=$(sunshine /api/pin | jq -r --arg addr "$addr" '
        .pairings | (map(select(.address | endswith($addr))) | select(length > 0)) // select(length == 1)
        | .[0].id // empty')
      [[ $id ]] && break
      sleep 0.5
    done
    [[ $id ]] && sunshine /api/pin -H 'Content-Type: application/json' \
        -d "$(jq -nc --arg id $id --arg pin $pin --arg name $2 '{pairing_id: $id, pin: $pin, name: $name}')" \
      | jq -e .status >/dev/null && ok=1
    # Moonlight writes the certificate down as it quits, so it gets a moment
    # to. flatpak kill, because killing the ssh leaves it running.
    repeat 20; do kill -0 $job 2>/dev/null || break; sleep 0.5; done
    dev "flatpak kill $moonlight" 2>/dev/null
    wait $job 2>/dev/null
    [[ $ok ]] && paired $1
  } always {
    # Stopped, it calls itself failed. It was inactive when I found it.
    [[ $started ]] && { systemctl --user stop sunshine; systemctl --user reset-failed sunshine 2>/dev/null }
  }
}

# What `root` runs, ahead of the calls each device turns out to need. What it
# needs of mine goes in front, so the rest can be bash as bash is written.
rootlib="decky=${(qq)decky} sshd_conf=${(qq)sshd_conf} sshd_want=${(qq)sshd_want}
$(cat <<'EOF'
H=~deck
fail=0

decky() {
  # Its installer exits 0 on an empty stdin, which is what a failed curl is.
  log=$(mktemp)
  curl -fsSL $decky | bash >$log 2>&1 && [ -x $H/homebrew/services/PluginLoader ] \
    || { cat $log >&2; echo "Decky's installer failed" >&2; fail=1; }
  rm -f $log
}

plugin() {  # NAME URL SHA256
  # What Decky does with a zip, down to who owns what, minus the prompt on
  # the device that its own install can't be talked out of. The zip's one
  # folder by its first entry, less the ./ some zippers put in front (which
  # alone would have me chowning every plugin there is).
  z=$(mktemp)
  curl -fsSL -o $z "$2" && { [ -z "$3" ] || echo "$3  $z" | sha256sum -c --status; } \
    && d=$(bsdtar -tf $z | sed 's|^\./||; s|/.*||' | grep -m1 .) && d=$H/homebrew/plugins/$d \
    && bsdtar -xf $z -C $H/homebrew/plugins \
    && { own=deck; jq -e '.flags // [] | index("root")' $d/plugin.json >/dev/null && own=root; :; } \
    && chown -R $own: $d && chown root: $d $d/plugin.json && chmod 755 $d $d/plugin.json \
    || { echo "$1: couldn't install it" >&2; fail=1; }
  rm -f $z
}

sshd_keys_only() {
  # The first value sshd reads for a keyword wins, so the Include goes on top
  # where there isn't one, and my file sorts ahead of its neighbours.
  main=/etc/ssh/sshd_config
  mkdir -p ${sshd_conf%/*} && echo "$sshd_want" >$sshd_conf
  grep -qiE '^[[:space:]]*Include[[:space:]]+(/etc/ssh/)?sshd_config\.d/\*' $main \
    || sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' $main
  # -i: sshd -T spoke lowercase until SteamOS's OpenSSH (10.4) decided otherwise.
  if sshd -t && sshd -T | grep -qix 'passwordauthentication no'; then
    systemctl reload sshd
  else
    rm -f $sshd_conf
    echo "sshd won't have it, or something outranks $sshd_conf; passwords still work" >&2
    fail=1
  fi
}
EOF
)"

(( $# )) || hey.abort "No host given"
[[ -f $pubkey ]] || hey.abort "No $pubkey for the device to let in"
hey.requires ssh curl jq tar

stage=$(mktemp -d) || exit 1
trap 'rm -rf $stage' EXIT
mkdir -p $cache

pass= sun_user= sun_pass= failed=
for host in "$@"; do
  hey.echo -c blue "# Provisioning $host"
  os=$(dev '. /etc/os-release && echo $ID') \
    || { hey.error "Can't log into $host"; failed=1; continue }
  [[ $os == steamos ]] \
    || { hey.error "$host runs ${os:-who knows what}, not SteamOS"; failed=1; continue }
  # Fremont is the Steam Machine. The Decks are Jupiter and Galileo.
  tv=
  [[ $(dev 'cat /sys/devices/virtual/dmi/id/product_name') == Fremont ]] && tv=1
  local -a todo=() left=()

  # Not ssh-copy-id: it tells what's missing by trying each key, and down a
  # connection that's already open every key works. By the key itself, not
  # the line: the same one under another comment is still there.
  hey.echo "SSH key"
  keyed=1
  if ! cut -d' ' -f1,2 $pubkey | deck 'grep -qFf - .ssh/authorized_keys 2>/dev/null'; then
    hey.echo -c green "  ${pubkey:t}"
    keyed=
    # The sed gives a last line with no newline one, or mine would join it.
    if [[ ! ${HEYDRYRUN:-} ]]; then
      deck 'umask 077; mkdir -p .ssh && touch .ssh/authorized_keys \
          && sed -i "\$a\\" .ssh/authorized_keys && cat >>.ssh/authorized_keys' <$pubkey \
        && keyed=1 || { hey.error "  Couldn't add it"; failed=1 }
    fi
  fi

  hey.echo "sshd"
  if [[ $(dev "cat $sshd_conf 2>/dev/null") != $sshd_want ]]; then
    hey.echo -c green "  keys only ($sshd_conf)"
    # Before I shut the other door: a login of its own, with nothing but a key.
    if [[ ${HEYDRYRUN:-} ]]; then
      :
    elif [[ $keyed ]] && ssh -o BatchMode=yes -o PreferredAuthentications=publickey \
        -o ControlPath=none -o User=deck $host true </dev/null 2>/dev/null; then
      todo+=( sshd_keys_only )
    else
      hey.error "  Can't log in with a key yet, so passwords stay"
      failed=1
    fi
  fi

  hey.echo "Decky Loader"
  if ! dev 'test -x homebrew/services/PluginLoader'; then
    hey.echo -c green "  its latest release"
    todo=( decky $todo )
    left+=( "Restart Steam, for Decky to show up in the Quick Access Menu" )
  fi

  hey.echo "Decky plugins"
  local -a have=( ${(f)"$(dev 'jq -r .name homebrew/plugins/*/plugin.json 2>/dev/null')"} ) new=()
  for spec in $plugins ${tv:+$tv_plugins}; do
    IFS='|' read -r name repo nightly <<<$spec
    (( $have[(Ie)$name] )) && continue
    if [[ $repo ]]; then found=$(github-asset $repo '\.zip$' $nightly); else found=$(store-zip $name); fi
    [[ $found ]] || { hey.error "  $name: couldn't find its zip"; failed=1; continue }
    hey.echo -c green "  $name (${${found%% *}:t})"
    [[ $name == 'Decky Sunshine' ]] && left+=( "Decky Sunshine: pair a Moonlight from its panel, in the Quick Access Menu" )
    new+=( "plugin ${(q)name} ${(q)found%% *} ${(q)found##* }" )
  done
  # After Decky, before sshd. Its loader only looks in plugins/ as it starts.
  (( $#new )) && todo=( ${(M)todo:#decky} $new 'systemctl restart plugin_loader || fail=1' ${todo:#decky} )

  hey.echo "EmuDeck"
  if ! dev 'test -x Applications/EmuDeck.AppImage'; then
    if found=$(github-asset EmuDeck/emudeck-electron 'x86_64\.AppImage$'); then
      hey.echo -c green "  ${${found%% *}:t}"
      [[ ${HEYDRYRUN:-} ]] || download Applications/EmuDeck.AppImage ${found%% *} ${found##* } \
        || { hey.error "  Couldn't download it"; failed=1 }
      left+=( "EmuDeck: run ~/Applications/EmuDeck.AppImage in Desktop Mode" )
    else
      hey.error "  Couldn't find its latest AppImage"
      failed=1
    fi
  fi

  # The Deck's build, on a Steam Machine too: it's the one EmuDeck would put
  # there, in the same place.
  hey.echo "ES-DE"
  if ! dev 'test -x Applications/ES-DE.AppImage'; then
    if found=$(esde-release LinuxSteamDeckAppImage); then
      hey.echo -c green "  ${${found%% *}:t}"
      [[ ${HEYDRYRUN:-} ]] || download Applications/ES-DE.AppImage ${found%% *} ${found##* } \
        || { hey.error "  Couldn't download it"; failed=1 }
    else
      hey.error "  Couldn't find its latest AppImage"
      failed=1
    fi
  fi

  hey.echo "RommDeck"
  if ! dev 'test -x .local/share/rommdeck/rommdeck'; then
    if found=$(github-asset s0liton/RommDeck 'x86_64\.tar\.gz$'); then
      hey.echo -c green "  ${${found%% *}:t}"
      # Its own installer does the rest, the service that syncs included.
      [[ ${HEYDRYRUN:-} ]] || { download .cache/rommdeck.tar.gz ${found%% *} ${found##* } \
          && dev 'd=$(mktemp -d) && tar -xzf .cache/rommdeck.tar.gz -C $d && $d/rommdeck/install.sh >/dev/null
                  rc=$?; rm -rf $d .cache/rommdeck.tar.gz; exit $rc' } \
        || { hey.error "  Couldn't install it"; failed=1 }
      left+=( "RommDeck: its first launch pairs it with RomM" )
    else
      hey.error "  Couldn't find its latest release"
      failed=1
    fi
  fi

  # Every release it has is a prerelease, which github-asset settles for.
  hey.echo "Recomp Launcher"
  if ! dev 'test -x Applications/RecompLauncher.AppImage'; then
    if found=$(github-asset elripalda/RecompLauncher 'amd64\.AppImage$'); then
      hey.echo -c green "  ${${found%% *}:t}"
      [[ ${HEYDRYRUN:-} ]] || download Applications/RecompLauncher.AppImage ${found%% *} ${found##* } \
        || { hey.error "  Couldn't download it"; failed=1 }
    else
      hey.error "  Couldn't find its latest AppImage"
      failed=1
    fi
  fi

  # The Deck is Zen 2 and has a build to itself. Zen 4's, named for another
  # handheld, is AVX-512 throughout. clzero, so that an Intel gets neither.
  hey.echo "Eden Nightly"
  flags=" $(dev "grep -m1 '^flags' /proc/cpuinfo") "
  build=amd64
  if [[ $flags == *' clzero '* && $flags == *' rdpid '* ]]; then
    build=steamdeck
    [[ $flags == *' avx512f '* ]] && build=rog-ally
  fi
  if found=$(eden-nightly $build-clang-pgo); then
    tag=${found##* }
    # EmuDeck "updating" Eden puts a release over my nightly without touching
    # the tag, and I'm none the wiser until the next night's build. Fine.
    if [[ $(dev 'test -x Applications/Eden.AppImage && cat Applications/.eden-nightly 2>/dev/null') != $tag ]]; then
      hey.echo -c green "  ${${found%% *}:t}"
      [[ ${HEYDRYRUN:-} ]] || { download Applications/Eden.AppImage ${found%% *} \
          && dev "echo $tag >Applications/.eden-nightly" } \
        || { hey.error "  Couldn't download it"; failed=1 }
    fi
  else
    hey.error "  Couldn't find the latest $build build"
    failed=1
  fi

  hey.echo "Moonlight"
  flatpak-app $moonlight
  if systemctl --user cat sunshine &>/dev/null; then
    me=$HOST.lan
    dev "getent hosts $me >/dev/null" || me=$(dev 'echo ${SSH_CLIENT%% *}')
    if ! paired $me; then
      hey.echo -c green "  paired with $me, as ${host%%.*}"
      [[ ${HEYDRYRUN:-} ]] || pair $me ${host%%.*} || { hey.error "  Couldn't pair them"; failed=1 }
    fi
  fi

  local -a want=( $shortcuts )
  if [[ $tv ]]; then
    hey.echo "Firefox, Jellyfin"
    flatpak-app $firefox
    flatpak-app $jellyfin
    want+=( $tv_shortcuts )

    # With an overlay up (the Quick Access Menu will do), gamescope hands the
    # TV a plane per layer, and Sunshine takes the last of them for the
    # screen: the overlay's, which is to say nothing, at sixty frames a
    # second. Composited, there's only the one to take. Says nothing, and so
    # waits for the next run, on a plugin that isn't loaded yet.
    hey.echo "Decky Sunshine"
    if [[ $(ask-plugin 'Decky Sunshine' get_force_composition 2>/dev/null) == false ]]; then
      hey.echo -c green "  composites while it's on"
      [[ ${HEYDRYRUN:-} ]] || ask-plugin 'Decky Sunshine' set_force_composition true >/dev/null \
        || { hey.error "  Couldn't switch that on"; failed=1 }
    fi
  fi

  # Last of what's installed, since it's what was installed that they start.
  # By shortcuts.vdf, which Steam rewrites the moment it's given one.
  hey.echo "Steam shortcuts"
  local -a known=( ${(f)"$(hey .steamos ls -n deck@$host 2>/dev/null)"} )
  debugger=
  for spec in $want; do
    IFS='|' read -r name exe opts fetch <<<$spec
    (( $known[(Ie)$name] )) && continue
    hey.echo -c green "  $name"
    [[ ${HEYDRYRUN:-} ]] && continue
    dev "test -x $exe" || continue
    if [[ ! $debugger ]]; then
      debugger=on
      dev 'curl -fs -m 3 -o /dev/null 127.0.0.1:8080/json || curl -fs -m 3 -o /dev/null 127.0.0.1:8081/json' \
        || { debugger=off; left+=( "Restart Steam and run this again, for the shortcuts it couldn't be given" ) }
    fi
    [[ $debugger == on ]] || continue
    to-steam $name $exe "$opts" ${=fetch} || { hey.error "    Couldn't add it"; failed=1 }
  done

  hey.echo "KRDP"
  if ! dev "test -s $krdp.crt -a -s $krdp.key"; then
    hey.echo -c green "  a certificate (~/$krdp.crt)"
    [[ ${HEYDRYRUN:-} ]] || dev "umask 077; mkdir -p ${krdp:h} && openssl req -x509 -nodes -newkey rsa:2048 \
        -days 3650 -subj /CN=${host%%.*} -keyout $krdp.key -out $krdp.crt 2>/dev/null" \
      || { hey.error "  Couldn't make one"; failed=1 }
  fi

  if (( $#todo )) && [[ ! ${HEYDRYRUN:-} ]]; then
    hey.echo "Applying, as root"
    todo=( $rootlib $todo 'exit $fail' )
    root ${(F)todo} || { hey.error "  Not all of it took"; failed=1 }
  fi

  (( $#left )) && hey.echo "Left for you, on the device"
  for note in $left; do hey.echo "  $note"; done
  echo
done

[[ ! $failed ]]
