#!/usr/bin/env zsh
# Set up my TrimUI Bricks with NextUI, Grout, packages, and shared config.
#
# SYNOPSIS:
#   hey .brick sync CARD...
#   hey .brick sync --ssh HOST...
#
# DESCRIPTION:
#   CARD is the root of a mounted SD card: blank (see SETUP), or with NextUI
#   installed, or freshly copied and not yet booted. Safe to re-run: files are
#   copied only when they differ, and settings already on the card win over
#   mine. The exceptions, which are always fixed: Grout's Pico-8 mapping, the
#   LEDs' colour and brightness, and the NextUI settings listed below (NextUI
#   writes every key out on first boot, so there'd be no telling its defaults
#   from a choice).
#
#   1. Unpacks the latest NextUI release's base zip onto a card with no NextUI
#      on it.
#
#   2. Installs the latest Grout, PICO.pak (Pico-8 standalone), NativeSSH,
#      Cheat Manager, Battery Care and NextUI Updater.
#
#      On an unbooted card, the release's own nextui.updater.pakz unpacks over
#      my Updater.pak at first boot. Re-run afterwards if that one's older.
#
#   3. Points Grout at my RomM, and maps Pico-8 to PICO.pak.
#
#      Not handled: Grout's save sync needs a one-time device registration in
#      its settings, and Grout must match RomM's version (this installs the
#      latest).
#
#   4. Unpacks Pico-8's Raspberry Pi build (pico/arm.zip in my RomM's
#      firmware) into Bios/PICO.
#
#   5. Caps charging at 80%. Roughly, while asleep: Battery Care can't count
#      from in there, so the charger gets a lower voltage to stop at instead.
#
#   6. Sets NextUI up: the Quick Menu as its first screen, battery percentage
#      and clock shown, haptics on, game art at half the screen's width, my
#      red for its main and accent colours, L4 (L3 on a plain Brick) opening
#      Grout and R4 (R3) Settings, and RetroAchievements enabled and logged
#      in.
#
#   7. Turns every LED red, at 80% brightness.
#
#   8. Leaves boot hooks that add my Wi-Fi network to the device's
#      wpa_supplicant.conf, make its sshd take my public key and no passwords,
#      set its timezone, and flash my boot logo.
#
#      The last two once per value; the logo needs magick to draw it.
#
#   9. With --ssh, sends what differs to the device and restarts NextUI if
#      its settings were among it.
#
#   Asks for a RomM client API token, my RetroAchievements login and the
#   Wi-Fi SSID/passphrase, only for a card that lacks them. An empty answer
#   skips that step (and, the RomM token being what fetches Pico-8, that one
#   too; it needs firmware.read). The RomM token and Wi-Fi passphrase land on
#   the card in plaintext, where Grout and wpa_supplicant want them anyway; the
#   RetroAchievements password goes to retroachievements.org and no further,
#   and only the login token it buys is kept.
#
# SETUP:
#   For a new card, or a new Brick.
#
#   1. Format the card FAT32:
#
#        sudo mkfs.vfat -F 32 -n BRICK /dev/sdX1
#
#   2. Mount the card and bootstrap NextUI and the rest to it (will prompt for
#      wifi, retroachievements api key, etc):
#
#        hey .brick sync /run/media/$USER/BRICK
#
#   3. Unmount it, put it in the Brick and turn it on. NextUI installs itself on
#      first boot and the hooks see to Wi-Fi, my ssh key, the timezone and the
#      logo (which shows from the boot after).
#
#   4. Turn on sshd: Tools > NativeSSH.
#
#   5. From here: `hey .brick sync --ssh HOST`.
#
# OPTIONS:
#   --ssh
#     Each CARD is an ssh host instead: a running Brick whose card is
#     provisioned in place, as root. Expects SSH keys to already be set up.
#     Restarts NextUI if needed.
#
# ARGUMENTS:
#   * CARD @files

romm=https://romm.home.lissner.net
pico8=pico/arm.zip  # under RomM's bios/
cache=${XDG_CACHE_HOME:-$HOME/.cache}/hey/brick
led_color=0xFF0000
led_brightness=80
timezone=America/Toronto
charge_limit=80  # Battery Care resumes 5% under it
sdcard=/mnt/SDCARD
pubkey=${XDG_CONFIG_HOME:-$HOME/.config}/ssh/id_ed25519.pub

# What --ssh fetches before provisioning: every file whose contents decide what
# I write, plus each pak's pak.json.
local -a state=(
  .userdata/shared/minuisettings.txt
  .userdata/shared/ledsettings_brick.txt
  .userdata/shared/ledsettings_brickpro.txt
  '.userdata/tg5040/Cheat Manager/settings.json'
  '.userdata/tg5040/Battery Care/settings.cfg'
  .userdata/tg5040/.hooks
  Tools/tg5040/Grout.pak/config.json
)

# repo|asset|path inside the archive|destination on the card
local -a paks=(
  'rommapp/grout|Grout.pak.zip|.|Tools/tg5040/Grout.pak'
  'josegonzalez/minui-pico-8-pak|PICO.pak.zip|.|Emus/tg5040/PICO.pak'
  'Helaas/nextui-nativessh-pak|NativeSSH.pak.zip|.|Tools/tg5040/NativeSSH.pak'
  'tfournier/nextui-cheat-manager|Cheat.Manager.pak.zip|.|Tools/tg5040/Cheat Manager.pak'
  'tyrannotorus/c-trimui-battery-care-pak|Battery.Care.pak.zip|Battery Care.pak|Tools/tg5040/Battery Care.pak'
  # The odd one out: every platform's copy, rooted at the card.
  'LoveRetro/nextui-updater-pak|nextui.updater.pakz|Tools/tg5040/Updater.pak|Tools/tg5040/Updater.pak'
)

function write-if-changed {  # FILE < CONTENT
  local new
  new=$(cat)
  [[ -f $1 && $(<$1) == $new ]] && return
  hey.echo -c green "  ${1#$card/}"
  [[ ${HEYDRYRUN:-} ]] && return
  mkdir -p ${1:h} && print -r -- $new >$1.new && mv -f $1.new $1
}

function write-hook {  # NAME [EVENT] < SCRIPT
  local hook=$hooks:h/${2:-boot}.d/$1
  write-if-changed $hook
  # run_hooks.sh execs it. The device mounts vfat fmask=0000, but this
  # machine's mount may not.
  [[ ${HEYDRYRUN:-} ]] || chmod +x $hook 2>/dev/null || :
}

function sync-dir {  # SRC DEST
  # Checksums, because vfat's 2s mtimes against the zips' local-time stamps
  # make -t a coin toss.
  [[ ${HEYDRYRUN:-} ]] || mkdir -p $2 || return
  local out
  out=$(rsync -rc ${HEYDRYRUN:+-n} --out-format=%n $1/ $2/) || return
  local -a files=( ${${(f)out}:#*/} )
  # Over ssh that's a count of what the mirror lacked, i.e. all of it.
  (( $#files )) && [[ ! $ssh ]] && hey.echo -c green "  $#files file(s) changed"
  return 0
}

function ask {  # VAR PROMPT [-s]
  # Once: an empty answer skips the step for every card after this one too.
  # --ssh blanks HEYDRYRUN (see below), and a dry run still shouldn't ask.
  HEYDRYRUN=$dryrun hey.ask -o "$@"
}

function pico8-bios {  # TOKEN
  # Once a run: one card's token buys the same zip as the next's.
  [[ -d $stage/pico8 ]] && return
  [[ $1 ]] || return
  local id zip=$cache/pico8-${pico8:t} auth="header = \"Authorization: Bearer $1\""
  # -K -, so the token never sees an argv.
  id=$(curl -fsS -K - $romm/api/firmware <<<$auth \
       | jq -er --arg path /$pico8 'first(.[] | select(.full_path | endswith($path)) | .id)') \
    && hey.fetch $zip $romm/api/firmware/$id/content/${pico8:t} -K - <<<$auth \
    || return
  # Everything's nested under arm/; PICO.pak wants it loose in Bios/PICO.
  unzip -qoj $zip -d $stage/pico8 || { rm -rf $stage/pico8; return 1 }
}

function remote {  # HOST COMMAND
  # My key's there already (the ssh hook below saw to it), so this never
  # stops to ask for anything. root is the only user it has.
  hey.ssh $stage -o BatchMode=yes -o User=root "$@"
}

function pull {  # HOST
  mkdir -p $card
  print -l -- $state ${^paks##*|}/pak.json \
    | remote $1 "cd $sdcard && while IFS= read -r f; do [ -e \"\$f\" ] && echo \"\$f\"; done | tar c -T -" \
    | tar x -C $card
}

function push {  # HOST
  # rsync -c by hand, the device having no rsync: it checks my sums, and gets
  # whatever fails.
  local sums out
  sums=$(cd $card && find . -type f -exec md5sum {} +)
  out=$(remote $1 "cd $sdcard && md5sum -c - 2>/dev/null" <<<$sums)
  [[ $out ]] || { hey.error "Couldn't compare against $1's card"; return 1 }
  local -a files=( ${${(M)${(f)out}:#*: FAILED}%: FAILED} )
  hey.echo -c green "  $#files file(s) ${dryrun:+to be }sent"
  [[ $dryrun ]] || (( ! $#files )) && return
  # -o, because vfat has no owners to restore and busybox would rather whine.
  { print -l -- $files; cd $card && find . -type d -empty } \
    | tar c -C $card -T - | remote $1 "tar x -o -C $sdcard && sync" || return
  # NextUI writes every setting it has in memory back out as it exits, and a
  # reboot is an exit, so mine wouldn't survive one. Shot dead it can't, and
  # launch.sh's loop starts a fresh one that reads them.
  [[ ${(M)files:#./.userdata/shared/*} ]] || return 0
  remote $1 'pidof nextui.elf >/dev/null && killall -9 nextui.elf' || hey.warn \
    "$1 isn't at its main menu. Whatever's running will write its own copy" \
    "of NextUI's settings over mine when it quits; go back to the menu and re-run."
}

zparseopts -D -F -- -ssh=ssh || exit 1
hey.requires curl jq unzip rsync
# Over ssh I provision a local mirror of the card and send what differs, so
# the mirror gets written to even on a dry run. Only ask and push hold back.
dryrun=${HEYDRYRUN:-}
[[ $ssh ]] && HEYDRYRUN=

stage=$(mktemp -d) || exit 1
trap 'rm -rf $stage' EXIT
mkdir -p $cache

(( $# )) || hey.abort "No SD card ${ssh:+host }given"
local -a bare=()
for card in "${@%/}"; do
  if [[ $ssh ]]; then
    remote $card "test -d $sdcard/.system" \
      || hey.abort "Can't reach $card, or it has no NextUI in $sdcard"
    continue
  fi
  # A fresh card only grows .system/ on first boot, and that install is a
  # plain unzip over the root, so everything I put here survives it.
  [[ -d $card/.system || -f $card/MinUI.zip ]] && continue
  # No NextUI at all gets one, but only on something mounted: a typo'd path
  # shouldn't end with a release spilled across my home directory.
  mountpoint -q $card \
    || hey.abort "$card has no NextUI on it (no .system/ or MinUI.zip), and isn't a mounted card to put one on"
  bare+=( $card )
done

if (( $#bare )); then
  hey.echo -c blue "# Fetching NextUI"
  # Its assets are named for the build date, so there's no latest/download/
  # URL to lean on like the paks'.
  url=$(curl -fsSL https://api.github.com/repos/LoveRetro/NextUI/releases/latest \
        | jq -er '.assets[] | select(.name | endswith("-base.zip")) | .browser_download_url') \
    || hey.abort "Couldn't find NextUI's latest -base.zip"
  nextui=$cache/${url:t}
  if [[ ! -f $nextui ]]; then
    rm -f $cache/NextUI-*-base.zip(N)
    curl -fsSL -o $nextui.part $url && mv -f $nextui.part $nextui \
      || hey.abort "Couldn't download ${url:t}"
  fi
fi

hey.echo -c blue "# Fetching paks"
for spec in $paks; do
  IFS='|' read -r repo asset src dest <<<$spec
  file=$cache/$asset
  hey.fetch $file https://github.com/$repo/releases/latest/download/$asset \
    || hey.abort "Couldn't download $repo's $asset"
  unzip -qo $file -d $stage/$asset || hey.abort "Couldn't unpack $asset"
  [[ -f $stage/$asset/$src/pak.json ]] || hey.abort "$asset has no $src/pak.json; layout changed?"
done

# The boot logo: my own blocky italics, drawn here so there's no binary to
# keep. PBM's 1 is black, hence the backwards tr. Full-screen (both Bricks
# are 1024x768), or "Loading..." couldn't reach the bottom edge.
function pbm {  # < ART
  local -a rows=( ${(f)"$(cat)"} )
  print P1 $#rows[1] $#rows
  print -l -- $rows | tr '.#' 10
}
if (( $+commands[magick] )); then
  pbm >$stage/logo.pbm <<'EOF'
...#####....###...##....##.#######.....######...#####..######..##...##
..##...##..##.##..###..###.##..........##...##.##...##.##...##.##..##.
..##......##...##.########.##..........##...##.##...##.##...##.##.##..
.##......##...##.##.##.##.##..........##...##.##...##.##...##.####....
.##.####.#######.##.##.##.######......##...##.##...##.######..###.....
.##...##.##...##.##....##.##..........##...##.##...##.##.##...####....
##...##.##...##.##....##.##..........##...##.##...##.##..##..##.##....
##...##.##...##.##....##.##..........##...##.##...##.##...##.##..##...
.#####..##...##.##....##.#######.....######...#####..##...##.##...##..
EOF
  pbm >$stage/loading.pbm <<'EOF'
#.................#.#................
#.................#..................
#.....##...###..###.#.###...###......
#....#..#.#..#.#..#.#.#..#.#..#......
#....#..#.#..#.#..#.#.#..#.#..#......
####..##...###..###.#.#..#..###.#.#.#
..............................#......
............................##.......
EOF
  magick -size 1024x768 xc:black \
    \( $stage/logo.pbm -scale 1000% \) -gravity center -composite \
    \( $stage/loading.pbm -scale 300% -fill '#444444' -opaque white \) \
    -gravity south -geometry +0+32 -composite \
    -type TrueColor BMP3:$stage/bootlogo.bmp || hey.abort "Couldn't render the boot logo"
else
  hey.warn "No magick in PATH; skipping the boot logo"
fi

# Unset, not empty: that's how `ask` tells never asked from skipped.
unset token ssid psk ra_user ra_pass ra_token
failed=
for target in "${@%/}"; do
  echo
  hey.echo -c blue "# Provisioning $target"
  card=$target
  if [[ $ssh ]]; then
    card=$stage/card/$target
    pull $target || hey.abort "Couldn't read $target's card"
  fi
  hooks=$card/.userdata/tg5040/.hooks/boot.d

  if (( $bare[(Ie)$card] )); then
    hey.echo "NextUI ${${${nextui:t:r}%-base}#NextUI-}"
    [[ ${HEYDRYRUN:-} ]] || unzip -qo $nextui -d $card || hey.abort "Couldn't unpack ${nextui:t}"
  fi

  for spec in $paks; do
    IFS='|' read -r repo asset src dest <<<$spec
    new=$(jq -r .version $stage/$asset/$src/pak.json)
    old=$(jq -r .version $card/$dest/pak.json 2>/dev/null)
    hey.echo "${dest:t:r} ${${old:#$new}:+$old -> }$new"
    sync-dir $stage/$asset/$src $card/$dest || { hey.error "Failed to copy $asset"; failed=1 }
  done

  # Grout lives in its pak dir and rewrites this file itself, hence a merge.
  hey.echo "Grout config"
  grout=$card/Tools/tg5040/Grout.pak/config.json
  config='{}'
  [[ -f $grout ]] && config=$(<$grout)
  has_token='any(.hosts[]?; .root_uri == $url and (.token // "") != "")'
  if [[ ! ${token-} ]] && ! jq -e --arg url $romm $has_token <<<$config >/dev/null; then
    ask token "RomM client API token for $romm (empty to skip)" -s
  fi
  # Grout hides platforms without a mapping and skips its mapping screen once
  # there are any, so pico alone would leave a fresh card with nothing else.
  # And its stock NextUI table sends Pico-8 to "Pico-8 (P8)" -- NextUI's own
  # fake-08, not PICO.pak -- so that one's forced.
  if config=$(TOKEN=${token-} jq --arg url $romm "
      def map(\$s; \$p): {(\$s): {slug: \$s, relative_path: \$p}};
      {language: \"en\", show_collections: true, api_timeout: 30, download_timeout: 3600,
       show_box_art: true, download_art: true, downloaded_games: \"mark\"} + .
      | .directory_mappings =
          map(\"gba\"; \"Game Boy Advance (GBA)\")
          + map(\"genesis\"; \"Sega Genesis (MD)\")
          + map(\"nes\"; \"Nintendo Entertainment System (FC)\")
          + map(\"psx\"; \"Sony PlayStation (PS)\")
          + map(\"snes\"; \"Super Nintendo Entertainment System (SFC)\")
          + (.directory_mappings // {})
          + map(\"pico\"; \"Pico-8 (PICO)\")
      | if env.TOKEN != \"\" and ($has_token | not)
        then .hosts = [.hosts[]? | select(.root_uri != \$url)]
                      + [{display_name: \"RomM\", root_uri: \$url, token: env.TOKEN}]
        else . end" <<<$config); then
    write-if-changed $grout <<<$config
  else
    hey.error "Couldn't merge $grout; left it alone"
    failed=1
  fi

  # RomM keeps Pico-8 with its firmware, and Grout's token opens that door
  # too, whether it's one I was just given or one the card already had.
  hey.echo "Pico-8 BIOS"
  if pico8-bios "$(jq -r --arg url $romm 'first(.hosts[]? | select(.root_uri == $url) | .token // empty)' <<<$config)"; then
    sync-dir $stage/pico8 $card/Bios/PICO || { hey.error "Failed to copy Pico-8"; failed=1 }
  else
    hey.warn "Couldn't get $pico8 out of $romm (no token, or one without firmware.read?); skipping"
  fi
  [[ ${HEYDRYRUN:-} ]] || mkdir -p "$card/Roms/Pico-8 (PICO)"

  # Skips its first-launch language picker.
  cheats="$card/.userdata/tg5040/Cheat Manager/settings.json"
  [[ -f $cheats ]] || write-if-changed $cheats <<<'{"language":"en"}'

  # Its boot hook is what arms the cap, and its launch.sh only installs that
  # on first launch, so without this the limit would sit there doing nothing.
  hey.echo "Battery Care"
  care="$card/.userdata/tg5040/Battery Care/settings.cfg"
  [[ -f $care ]] || write-if-changed $care <<<"target=$charge_limit"
  write-hook battery-care.sh <"$stage/Battery.Care.pak.zip/Battery Care.pak/hooks/boot.sh"
  # Its daemon is a shell loop, and deep sleep freezes it mid-nap while the
  # PMIC charges on to 100% without it. Which is how I charge the thing. So
  # going under, the charger is told to stop at a lower voltage (hardware
  # needs no daemon), and coming back it gets its 4.2V and its minder again.
  for event in pre-sleep post-resume; do
    write-hook battery-care.sh $event <<'EOF'
#!/bin/sh
# Installed by `hey .brick sync`: caps the AXP2202's charge voltage (reg 0x64,
# bits 2:0) for as long as the device sleeps, standing in for Battery Care.
REGS=/sys/kernel/debug/regmap/6-0034/registers
CFG="${USERDATA_PATH:-/mnt/SDCARD/.userdata/tg5040}/Battery Care/settings.cfg"
cv=2  # 4.2V, stock
if [ "$HOOK_PHASE" = pre ]; then
	target=$(sed -n 's/^target=//p' "$CFG" 2>/dev/null | tr -d '[:space:]')
	case "$target" in ''|*[!0-9]*) exit 0 ;; esac
	if [ "$target" -le 85 ]; then cv=0    # 4.0V, 80% or so
	elif [ "$target" -le 95 ]; then cv=1  # 4.1V, 90% or so
	fi
fi
old=$(awk '$1 == "64:" { print $2 }' $REGS 2>/dev/null)
[ -n "$old" ] && printf '64 %02x\n' $(( 0x$old & ~7 | cv )) >$REGS
EOF
  done

  # fnNaction is L4/R4 on the Pro, L3/R3 on the plain Brick. The games log in
  # with raToken, which NextUI trades my password for when I press
  # Authenticate (no, the Web API key won't do). I do the trade here, so the
  # password never has to touch the card.
  hey.echo "NextUI settings"
  settings=$card/.userdata/shared/minuisettings.txt
  local -a lines=() want=(
    batteryperc 1  showclock 1  haptics 1  artWidth 50
    defaultView 2  # Quick Menu
    # RRGGBBAA: main, then primary accent. A named palette would no longer
    # describe them, so it's back to Custom.
    palette ''  color1 0xFF2020FF  color2 0xFF00005F
    fn1action pak:Grout.pak  fn2action pak:Settings.pak
    raEnable 1
  )
  [[ -f $settings ]] && lines=( ${(f)"$(<$settings)"} )
  if [[ ! ${${(M)lines:#raUsername=*}#*=} || ! ${${(M)lines:#raToken=*}#*=} ]]; then
    if [[ ! ${ra_token-} ]]; then
      ask ra_user "RetroAchievements username (empty to skip)"
      [[ ${ra_user-} ]] && ask ra_pass "RetroAchievements password for $ra_user" -s
      # -A, because they ask that a client say who it is. A password they
      # turned down stays empty, so the next card doesn't ask for it again.
      if [[ ${ra_pass-} ]] && ! ra_token=$(print -rn -- $ra_pass | curl -fsS -A hey-brick \
          -d r=login --data-urlencode u=$ra_user --data-urlencode p@- \
          https://retroachievements.org/dorequest.php | jq -er 'select(.Success).Token'); then
        hey.warn "RetroAchievements login failed; log in on the device instead"
        ra_pass=
      fi
    fi
    [[ ${ra_user-} ]] && want+=( raUsername $ra_user )
    [[ ${ra_token-} ]] && want+=( raToken $ra_token raAuthenticated 1 )
  fi
  # (i) is one past the end when there's no such line, which appends.
  for key value in "$want[@]"; do lines[${lines[(i)$key=*]}]=$key=$value; done
  print -rl -- $lines | write-if-changed $settings

  # NextUI reads these at boot, one file per model, and falls back to a dim
  # purple without them. LedControl.pak only seeds its own where there's none.
  # In a file that's already there, only the colour and brightness are mine.
  hey.echo "LEDs"
  for model zones in brick 'f1 f2 m lr' brickpro 'f1 f2 m lr rear'; do
    leds=$card/.userdata/shared/ledsettings_$model.txt
    if [[ -f $leds ]]; then
      sed -E "s/^(color[12])=.*/\\1=$led_color/; s/^brightness=.*/brightness=$led_brightness/" $leds
    else
      for zone in ${=zones}; do
        print -l "[$zone]" effect=4 color1=$led_color color2=$led_color speed=1000 \
          brightness=$led_brightness trigger=1 filename=$zone inbrightness=100 ''
      done
    fi | write-if-changed $leds
  done

  # Wi-Fi lives in /etc/wifi on the device's internal flash, out of the card's
  # reach, so a boot hook carries the network over. NextUI starts
  # wpa_supplicant in the background *before* running .hooks/boot.d/*.sh, so
  # the hook can beat wifi_init.sh to creating the conf, hence its header.
  hey.echo "Wi-Fi hook"
  if [[ ! $ssh && ! -f $hooks/wifi.network ]]; then
    ask ssid "Wi-Fi SSID (empty to skip)"
    [[ ${ssid-} ]] && ask psk "Passphrase for $ssid" -s
    if [[ ${ssid-} && ${psk-} ]]; then
      [[ $ssid$psk == *[\"$'\n']* ]] && hey.abort "wpa_supplicant can't take a \" or newline here"
      write-if-changed $hooks/wifi.network <<<$'network={\n\tssid="'$ssid$'"\n\tpsk="'$psk$'"\n}'
    fi
  fi
  if [[ -f $hooks/wifi.network ]]; then
    write-hook wifi.sync.sh <<'EOF'
#!/bin/sh
# Installed by `hey .brick sync`: adds wifi.network to wpa_supplicant's config
# unless its SSID is already there.
NET="$(dirname "$0")/wifi.network"
CONF=/etc/wifi/wpa_supplicant.conf
[ -f "$NET" ] || exit 0
ssid=$(grep -m1 'ssid=' "$NET" | sed 's/^[[:space:]]*//')
grep -qF "$ssid" "$CONF" 2>/dev/null && exit 0
mkdir -p /etc/wifi
[ -f "$CONF" ] || printf 'ctrl_interface=/etc/wifi/sockets\ndisable_scan_offload=1\nupdate_config=1\nwowlan_triggers=any\n' >"$CONF"
{ echo; cat "$NET"; } >>"$CONF"
wpa_cli -p /etc/wifi/sockets -i wlan0 reconfigure >/dev/null 2>&1 || :
EOF
  fi

  # And sshd's config. Stock is root/tina over password; this swaps that for
  # my key. It doesn't turn sshd *on*: that's still NativeSSH's switch.
  hey.echo "SSH key"
  if [[ -f $pubkey ]]; then
    write-if-changed $hooks/ssh.pub <$pubkey
    write-hook ssh.sync.sh <<'EOF'
#!/bin/sh
# Installed by `hey .brick sync`: lets ssh.pub in and passwords out. The first
# value sshd reads for a keyword wins, hence mine go on top. Anything sshd -t
# dislikes is left unapplied, with its complaint in ssh.log, so a bad guess
# about this firmware can't lock me out.
DIR="$(dirname "$0")"
PUB="$DIR/ssh.pub"
CONF=/etc/ssh/sshd_config
KEYS=/etc/ssh/authorized_keys
[ -f "$PUB" ] && [ -f $CONF ] || exit 0
cmp -s "$PUB" $KEYS || { cp "$PUB" $KEYS && chmod 600 $KEYS; } || exit 0
{
	echo "PubkeyAuthentication yes"
	echo "PasswordAuthentication no"
	echo "AuthorizedKeysFile $KEYS .ssh/authorized_keys"
	grep -viE '^[[:space:]]*(PubkeyAuthentication|PasswordAuthentication|AuthorizedKeysFile)[[:space:]]' $CONF
} >$CONF.new
if cmp -s $CONF.new $CONF; then
	rm -f $CONF.new
elif /usr/sbin/sshd -t -f $CONF.new >"$DIR/ssh.log" 2>&1; then
	mv -f $CONF.new $CONF && rm -f "$DIR/ssh.log"
	killall -HUP sshd 2>/dev/null
else
	rm -f $CONF.new
fi
EOF
  else
    hey.warn "No $pubkey; skipping"
  fi

  # So does the timezone, in uci. Same once-only dance as the logo below.
  hey.echo "Timezone"
  [[ $(cat $hooks/timezone{,.done} 2>/dev/null) == *$timezone* ]] \
    || write-if-changed $hooks/timezone <<<$timezone
  write-hook timezone.sync.sh <<'EOF'
#!/bin/sh
# Installed by `hey .brick sync`: sets the timezone the way Settings does, once.
# NextUI starts after me and links /tmp/localtime from what uci says.
TZF="$(dirname "$0")/timezone"
[ -f "$TZF" ] || exit 0
tz=$(cat "$TZF")
[ -e "/usr/share/zoneinfo/$tz" ] || exit 0
uci set system.@system[0].zonename="$tz" || exit 0
uci del -q system.@system[0].timezone
uci commit system && mv -f "$TZF" "$TZF.done"
EOF

  # The logo lives on the internal flash too, on a partition the bootloader
  # reads, so another hook does what Bootlogo.pak does. Once: it renames the
  # bmp when it's done, so a logo picked on the device later isn't stomped on
  # every boot, and I only send a new one when mine has changed.
  if [[ -f $stage/bootlogo.bmp ]]; then
    hey.echo "Boot logo"
    if ! cmp -s $stage/bootlogo.bmp $hooks/bootlogo.bmp \
        && ! cmp -s $stage/bootlogo.bmp $hooks/bootlogo.bmp.done; then
      hey.echo -c green "  ${hooks#$card/}/bootlogo.bmp"
      [[ ${HEYDRYRUN:-} ]] || { mkdir -p $hooks && cp $stage/bootlogo.bmp $hooks/bootlogo.bmp }
    fi
    write-hook bootlogo.sync.sh <<'EOF'
#!/bin/sh
# Installed by `hey .brick sync`: flashes bootlogo.bmp over the bootloader's,
# once. No bootlogo.bmp on the partition means it isn't the one I think it is.
BMP="$(dirname "$0")/bootlogo.bmp"
MNT=/tmp/bootlogo
[ -f "$BMP" ] || exit 0
mkdir -p $MNT && mount -t vfat /dev/mmcblk0p1 $MNT || exit 0
[ -f $MNT/bootlogo.bmp ] && cp "$BMP" $MNT/bootlogo.bmp && sync && mv -f "$BMP" "$BMP.done"
umount $MNT
EOF
  fi

  if [[ $ssh ]]; then
    hey.echo "Sending"
    push $target || { hey.error "Failed to copy to $target"; failed=1 }
  elif [[ ! $dryrun ]]; then
    sync
  fi
done

[[ ! $failed ]]
