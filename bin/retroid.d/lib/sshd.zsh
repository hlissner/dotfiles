# The root sshd my Retroids get, for sync.zsh to source. `sshd-stage` leaves
# what belongs in hey/ on a card in $stage/hey. Wants $cache, $stage, $port
# and $pubkey of whoever sources it.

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
CONF
chmod 600 $D/authorized_keys $D/sshd_config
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
  # `hey .retroid wakelock`'s lock: I'm in here over ssh with the screen off,
  # and typing doesn't add up to a megabyte.
  read locks </sys/power/wake_lock
  case " $locks " in *" hey-wakelock "*) since=; continue ;; esac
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
