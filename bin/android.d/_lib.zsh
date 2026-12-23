# Not a command: what sync.zsh and setup.d/* have in common. Sourced, and kept
# without its x bit so no scan of this directory takes it for one.

port=22  # what the root sshd listens on, and my ssh config expects of these
data=/data/media/0/Android/data  # /sdcard's, minus the FUSE that won't chown
documents=content://com.android.externalstorage.documents
hey=Download/hey  # on the card; sync.zsh's launcher spells it out again
# Where each firmware keeps the thing that runs it.
runner="Settings > Handheld Settings > Advanced > Run script as root (on an Odin: Settings > Odin Settings > Run script as Root)"

cache=${XDG_CACHE_HOME:-$HOME/.cache}/hey/android

# model|OWNER/REPO|asset
#
# The Turnip each handheld's Adreno gets, in every emulator that takes one,
# at its latest release. Model: a pattern for ro.product.model. Asset: a
# regex for the one zip of a release that's it. The Nova's and the Odin's are
# guesses at what they'll call themselves, until they're here; so is which of
# StevenMX's many zips an Adreno 830 wants.
drivers=(
  '*Duo*|sherft2607/turnip-adreno722-duo|\.zip$'
  '*Pocket 6*|MrPurple666/purple-turnip|\.zip$'
  '*Nova*|MrPurple666/purple-turnip|\.zip$'
  '*Odin*|StevenMXZ/Adreno-Tools-Drivers|^Turnip_Gen8_V[0-9]+\.zip$'
)

# sync.zsh lends its own to the setup scripts it runs, and with it the one
# ssh connection kept inside.
if [[ ${HEYANDROIDSTAGE-} ]]; then
  stage=$HEYANDROIDSTAGE
else
  stage=$(mktemp -d) || exit 1
  trap 'rm -rf $stage' EXIT
fi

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

function rooted {  # (of $host)
  # The uid, not the name: Termux's sshd lets anyone in as "root".
  [[ $(dev 'id -u' 2>/dev/null) == 0 ]] || hey.abort \
    "No root sshd on $host. A boot normally brings it back on its own; if this is the first run, or the firmware has no boot hook, run $hey/root-sshd.sh off its SD card: $runner." \
    "A card without one gets it from \`hey .android sync CARD\`."
}

function probe {  # (of $host) -> $model $sdk $vol $sd $card
  model=$(dev "getprop ro.product.model")
  sdk=$(dev "getprop ro.build.version.sdk")
  local -a cards=( ${(M)${(f)"$(dev "sm list-volumes public")"}:#* mounted *} )
  vol=${cards[1]##* }
  # The card as apps see it, and as root does, without the FUSE in between.
  sd=/storage/$vol card=/mnt/media_rw/$vol
  [[ $vol ]]
}

function installed {  # PACKAGE
  dev "test -d /data/data/$1"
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

function labelled {  # TOP PATH...
  # Root's files come out without the app's SELinux categories, which it can
  # read but never again replace. restorecon only half fixes that; the app's
  # own top dir knows better.
  print -r -- "chcon -R \$(stat -c %C $1) ${@:2}"
}

function write {  # PACKAGE FILE MODE [>>] < CONTENT
  local top=$data/$1 group= own=
  # In its private data only the dir under the top is mine to hand back: the
  # caches beside it have a group of their own.
  [[ $2 == $data/* ]] || top=/data/data/$1/${${2#/data/data/$1/}%%/*} group=%g
  # On the card itself there's no owner to be: exFAT has no word for one.
  [[ $2 == /mnt/media_rw/* ]] || own="&& chown -R $(owner $1 $group) $top && chmod $3 ${(qq)2} && $(labelled $top ${(qq)2})"
  # Whoever owns it writes it back out as it quits, over mine. Shot dead it
  # can't. And root's files are root's, which is no use to the app.
  dev "am force-stop $1"
  # -R: on a fresh install mkdir made every dir on the way down.
  root "mkdir -p ${(qq)2:h} && cat ${4:->}${(qq)2} $own" || fail "Couldn't write it"
}

# The three ways these apps keep their settings, each a filter: the file as it
# is on stdin, as I'd have it on stdout, and a line on stderr for every row
# that wasn't already so. Rows are theirs alone to change; the rest of the
# file passes through as the app left it.

function merge-ini {  # SEPARATOR ROW... ; ROW: section|key|value
  # No section is a flat file: retroarch.cfg, or the top of a YAML one. The
  # separator is only for what I add; a line that's there keeps its own.
  # In the environment: -v would have its way with every backslash in them.
  ROWS=${(pj:\x1e:)@[2,-1]} LC_ALL=C awk -v sep=$1 '
    BEGIN {
      mark = substr(sep, match(sep, /[^ ]/), 1)
      n = split(ENVIRON["ROWS"], row, "\x1e")
      for (i = 1; i <= n; i++) {
        a = index(row[i], "|"); s = substr(row[i], 1, a - 1); r = substr(row[i], a + 1)
        b = index(r, "|"); k = substr(r, 1, b - 1)
        want[s, k] = substr(r, b + 1); keys[s] = keys[s] "\x1e" k
        if (!(s in known)) { known[s]; order[++sections] = s }
      }
    }
    function rest(s,    m, i, k) {
      m = split(keys[s], k, "\x1e")
      for (i = 2; i <= m; i++) if (!((s, k[i]) in seen)) {
        seen[s, k[i]]; print k[i] sep want[s, k[i]]
        print k[i] sep want[s, k[i]] >"/dev/stderr"
      }
    }
    # PPSSPP opens its files with a byte order mark, and so its first section.
    /^(\xef\xbb\xbf)?\[.*\][ \t\r]*$/ {
      rest(cur); cur = $0; sub(/^(\xef\xbb\xbf)?\[/, "", cur); sub(/\][ \t\r]*$/, "", cur)
      opened[cur]; print; next
    }
    {
      i = index($0, mark); k = substr($0, 1, i - 1); sub(/[ \t]+$/, "", k)
      if (i && (cur, k) in want && !((cur, k) in seen)) {
        seen[cur, k]; v = substr($0, i + 1); match(v, /^[ \t]*/)
        line = substr($0, 1, i) substr(v, 1, RLENGTH) want[cur, k]
        if (line != $0) print k sep want[cur, k] >"/dev/stderr"
        print line; next
      }
      print
    }
    END {
      rest(cur)
      for (i = 1; i <= sections; i++) if (order[i] != "" && !(order[i] in opened)) {
        print "[" order[i] "]"; rest(order[i])
      }
    }'
}

function merge-prefs {  # ROW... ; ROW: type|name|value
  # An Android SharedPreferences file, an entry to a line. No <set>s, and no
  # string with a newline in it: none of mine has one.
  ROWS=${(pj:\x1e:)@} awk '
    BEGIN {
      n = split(ENVIRON["ROWS"], row, "\x1e")
      for (i = 1; i <= n; i++) {
        a = index(row[i], "|"); t = substr(row[i], 1, a - 1); r = substr(row[i], a + 1)
        b = index(r, "|"); k = substr(r, 1, b - 1); v = substr(r, b + 1)
        gsub(/&/, "\\&amp;", v); gsub(/</, "\\&lt;", v); gsub(/>/, "\\&gt;", v); gsub(/"/, "\\&quot;", v)
        want[k] = t == "string" ? "    <string name=\"" k "\">" v "</string>" \
                                : "    <" t " name=\"" k "\" value=\"" v "\" />"
        said[k] = k " = " substr(row[i], a + b + 1); order[i] = k
      }
    }
    function rest(    i) {
      for (i = 1; i <= n; i++) if (!(order[i] in seen)) {
        seen[order[i]]; print want[order[i]]; print said[order[i]] >"/dev/stderr"
      }
    }
    # Android writes an empty one with no </map> to put anything in front of,
    # and there is no file at all before the first launch.
    /<map *\/>/ { print "<map>"; rest(); print "</map>"; closed = 1; next }
    /<\/map>/ { rest(); print; closed = 1; next }
    match($0, /name="[^"]*"/) {
      k = substr($0, RSTART + 6, RLENGTH - 7)
      if (k in want) {
        if (!(k in seen) && $0 != want[k]) print said[k] >"/dev/stderr"
        if (!(k in seen)) print want[k]
        seen[k]; next
      }
    }
    { print; lines++ }
    END {
      if (closed) exit
      if (!lines) print "<?xml version=\x27" "1.0\x27 encoding=\x27utf-8\x27 standalone=\x27yes\x27 ?>"
      print "<map>"; rest(); print "</map>"
    }'
}

function merge-datastore {  # ROW... ; ROW: type|key|value
  # A Jetpack DataStore's PreferenceMap, which is protobuf: a map<string,
  # Value>, Value being a oneof with a field per type. An entry I have no row
  # for goes back out byte for byte.
  perl -e '
    binmode STDIN; binmode STDOUT; local $/; my $in = <STDIN> // "";
    my %field = (bool => 1, float => 2, int => 3, long => 4, string => 5);
    sub get { my ($s, $p) = @_; my ($n, $shift) = (0, 0);
      while (1) { my $c = ord substr $$s, $$p++, 1; $n |= ($c & 127) << $shift; last unless $c & 128; $shift += 7 } $n }
    sub put { my $n = shift; my $out = "";
      while ($n > 127) { $out .= chr($n & 127 | 128); $n >>= 7 } $out . chr $n }
    sub chunk { put($_[0] << 3 | 2) . put(length $_[1]) . $_[1] }
    my (%want, @order);
    for (@ARGV) { my ($t, $k, $v) = split /\|/, $_, 3; push @order, $k;
      my $f = $field{$t} or die "merge-datastore: no such type as $t\n";
      my $value = $t eq "string" ? chunk(5, $v)
                : $t eq "float"  ? put(2 << 3 | 5) . pack("f<", $v)
                # A negative one is ten bytes of twos complement, and none of mine is.
                : put($f << 3) . put($t eq "bool" ? ($v eq "true" ? 1 : 0) : $v);
      $want{$k} = [ chunk(1, chunk(1, $k) . chunk(2, $value)), "$k = $v" ] }
    my ($p, %seen) = (0);
    while ($p < length $in) {
      my $start = $p; get(\$in, \$p); my $len = get(\$in, \$p);
      my $entry = substr $in, $p, $len; $p += $len;
      my $q = 0; get(\$entry, \$q); my $klen = get(\$entry, \$q); my $k = substr $entry, $q, $klen;
      my $raw = substr $in, $start, $p - $start;
      if (my $w = $want{$k}) {
        next if $seen{$k}++;
        print STDERR "$w->[1]\n" if $raw ne $w->[0];
        $raw = $w->[0];
      }
      print $raw;
    }
    for (@order) { next if $seen{$_}++; print $want{$_}[0]; print STDERR "$want{$_}[1]\n" }
  ' -- "$@"
}

function read-datastore {  # KEY < FILE -> its value
  # The other way: what the app has for a key, for the settings I'd only
  # amend, or only give it when it has none. Nothing for a key it lacks, or
  # for a float.
  perl -e '
    binmode STDIN; local $/; my $in = <STDIN> // "";
    sub get { my ($s, $p) = @_; my ($n, $shift) = (0, 0);
      while (1) { my $c = ord substr $$s, $$p++, 1; $n |= ($c & 127) << $shift; last unless $c & 128; $shift += 7 } $n }
    my $p = 0;
    while ($p < length $in) {
      get(\$in, \$p); my $len = get(\$in, \$p);
      my $entry = substr $in, $p, $len; $p += $len;
      my $q = 0; get(\$entry, \$q); my $klen = get(\$entry, \$q);
      next unless substr($entry, $q, $klen) eq $ARGV[0];
      $q += $klen; get(\$entry, \$q); get(\$entry, \$q);
      my $wire = get(\$entry, \$q) & 7; my $n = $wire == 5 ? 0 : get(\$entry, \$q);
      print $wire == 2 ? substr($entry, $q, $n) : $wire == 0 ? $n : "", "\n";
      last;
    }' -- $1
}

function sqlite {  # (on $host)
  # Android has no sqlite3, so mine rides in with the sshd (sync.zsh's
  # bundle). A handheld whose sshd predates that has it on the card and not
  # yet unpacked, and I'm not waiting for a reboot. -n: not over the sshd I'm
  # talking through.
  local tmp=/data/local/hey/unpack
  dev "command -v sqlite3" >/dev/null && return
  [[ ${HEYDRYRUN:-} ]] && return 1
  dev "rm -rf $tmp && mkdir -p $tmp && tar x -f ${(qq)card}/$hey/bundle.tar -C $tmp \
      && cp -a -n $tmp/usr/. /data/local/hey/usr/; rm -rf $tmp; command -v sqlite3" >/dev/null 2>&1
}

function sql {  # PACKAGE DATABASE < SQL -> what it selects
  # The app can stay up for it: sqlite shares a file with another sqlite, which
  # is more than can be said for a database I'd pull, edit and push back under
  # a launcher that's up again a second after I kill it. What the app holds
  # in memory is the caller's to force-stop away.
  root "sqlite3 -batch -bail /data/data/$1/databases/$2"
}

function releases {  # OWNER/REPO -> FILE
  local file=$cache/releases/${1:l:gs,/,_,}.json
  # Kept a quarter of an hour, so doing the two handhelds one after the other
  # (or the same one twice) doesn't eat the hour's allowance.
  hey.fetch -m 15 $file "https://api.github.com/repos/$1/releases?per_page=10" && print -r -- $file
}

function driver {  # (for $model) -> $driver, the zip, and $driver_lib
  # Nothing to say when there's none for the model: that's a handheld whose
  # emulators keep the driver they shipped with.
  local row where repo asset file url
  driver= driver_lib=
  for row in $drivers; do
    IFS='|' read -r where repo asset <<<$row
    [[ $model == $~where ]] && break
    repo=
  done
  [[ $repo ]] || return 1
  hey.requires jq unzip
  # The newest release that has such a zip: StevenMX's latest is as often a
  # patch for some other GPU.
  file=$(releases $repo) \
    && url=$(jq -er --arg re $asset 'first(.[] | select(.draft or .prerelease | not) | .assets[]
                                           | select(.name | test($re; "i")) | .browser_download_url)' $file) \
    && hey.fetch $cache/drivers/${url:t} $url \
    && driver_lib=$(unzip -p $cache/drivers/${url:t} meta.json | jq -er .libraryName) \
    || { fail "Couldn't fetch $repo's latest driver"; return 1 }
  driver=$cache/drivers/${url:t}
}

function unpack-driver {  # PACKAGE DIR [COMMAND]
  # $driver's files into DIR, which is in PACKAGE's private data, unless the
  # library there is already this one. COMMAND: what else the app expects to
  # find, run in DIR. Everything an app does on installing one, short of
  # naming it in its settings.
  local mine theirs top=/data/data/$1/${${2#/data/data/$1/}%%/*}
  mine=$(unzip -p $driver $driver_lib | sha256sum)
  theirs=$(dev "sha256sum ${(qq)2}/$driver_lib 2>/dev/null")
  [[ ${theirs%% *} == ${mine%% *} ]] && return
  hey.echo -c green "  driver: ${driver:t:r}"
  [[ ${HEYDRYRUN:-} ]] && return
  dev "am force-stop $1"
  root "rm -rf ${(qq)2} && mkdir -p ${(qq)2} && cd ${(qq)2} && cat >.zip && unzip -q -o .zip && rm .zip \
      && chmod 600 * && { ${3:-:}; } && chown -R $(owner $1 %g) $top && chmod -R u=rwX,go= ${(qq)2} && $(labelled $top ${(qq)2})" <$driver \
    && changed=1 || fail "Couldn't install it"
}

function apply {  # PACKAGE FILE MODE FORMAT ROW...
  # FORMAT: prefs, datastore, or ini with the separator it'd write a new key
  # with on the end: "ini = ", "ini=", "ini: ".
  local line
  local -a merge=( merge-${4%%[^a-z]*} )
  [[ $4 == ini* ]] && merge+=( "${4#ini}" )
  dev "cat ${(qq)2} 2>/dev/null" >$stage/old
  $merge "${@:5}" <$stage/old >$stage/new 2>$stage/said || { fail "Couldn't make sense of $2"; return 1 }
  cmp -s $stage/old $stage/new && return
  # Not the token: a terminal has a scrollback, and I have a habit of pasting it.
  for line in ${(f)"$(<$stage/said)"}; do
    hey.echo -c green "  ${2:t}: ${line/${ra_token:-$'\x1e'}/(a token)}"
  done
  [[ ${HEYDRYRUN:-} ]] && return
  write $1 $2 $3 <$stage/new && changed=1
}

function has {  # FORMAT ROW < FILE
  # Whether the file has anything for what ROW would set, whatever it is.
  local a b
  IFS='|' read -r a b _ <<<$2
  case $1 in
    datastore) [[ $(read-datastore $b) ]] ;;
    prefs) grep -q "name=\"$b\">[^<]" ;;
    ini*) LC_ALL=C awk -v s=$a -v k=$b -v mark=${${1#ini}// } '
      /^(\xef\xbb\xbf)?\[.*\][ \t\r]*$/ { cur = $0; sub(/^[^[]*\[/, "", cur); sub(/\][ \t\r]*$/, "", cur); next }
      cur == s && (i = index($0, mark)) {
        key = substr($0, 1, i - 1); sub(/[ \t]+$/, "", key)
        v = substr($0, i + 1); gsub(/[ \t\r"]/, "", v)
        if (key == k && v != "") found = 1
      }
      END { exit !found }' ;;
  esac
}

function ra-login {  # -> $ra_user $ra_token
  # My RetroAchievements password, traded here for the token an emulator
  # would trade it for on the device, so it never touches one. Asked for once
  # a run, by whichever app lacks a login first: every setup script is a
  # process of its own, and $stage is what they share. A username I skipped
  # or a password they turned down is remembered there too.
  local ra_pass
  if [[ ! -e $stage/ra ]]; then
    hey.requires curl jq
    ra_user= ra_token=
    hey.ask ra_user "RetroAchievements username (empty to skip)"
    [[ $ra_user ]] && hey.ask -s ra_pass "RetroAchievements password for $ra_user"
    # -A, because they ask that a client say who it is.
    if [[ ${ra_pass-} ]] && ! ra_token=$(print -rn -- $ra_pass | curl -fsS -A hey-android \
        -d r=login --data-urlencode u=$ra_user --data-urlencode p@- \
        https://retroachievements.org/dorequest.php | jq -er 'select(.Success).Token'); then
      hey.warn "RetroAchievements login failed; log in on the device instead"
      ra_token=
    fi
    print -rl -- "$ra_user" "$ra_token" >$stage/ra
  fi
  { read -r ra_user; read -r ra_token } <$stage/ra
  [[ $ra_token ]]
}

function cheevos {  # PACKAGE FILE MODE FORMAT ROW... TOKEN-ROW
  # Signs an app in to RetroAchievements, if it isn't: rows as FORMAT has
  # them, with {user} and {token} for the login. The last is the one whose
  # being there counts as signed in. Never over a token the app has: it may
  # well be a newer one than mine.
  dev "cat ${(qq)2} 2>/dev/null" | has $4 $@[-1] && return
  ra-login || return 0
  local -a rows=( "${@:5}" )
  rows=( ${rows//'{user}'/$ra_user} )
  apply $1 $2 $3 $4 ${rows//'{token}'/$ra_token}
}

function tree {  # PATH -> the folder picker's name for PATH on the card
  print -r -- $documents/tree/$vol%3A${${1//\//%2F}// /%20}
}

function expand {  # STRING, with {sd}, {vol} and {tree:PATH} filled in
  local s=${${1//'{sd}'/$sd}//'{vol}'/$vol}
  while [[ $s =~ '\{tree:([^}]*)\}' ]]; do s=${s/"{tree:$match[1]}"/$(tree $match[1])}; done
  print -r -- $s
}

function configure {  # PACKAGE DIR MODE FORMAT ROW... ; ROW: where|file|...
  # A table of settings, one row each, onto the files under DIR they name.
  # Where: a pattern for the model (ro.product.model) the row is for. The rest
  # of a row is the FORMAT's own (see merge-*).
  local row where file rest
  local -a files=()
  local -A rows=()
  for row in "${@:5}"; do
    IFS='|' read -r where file rest <<<$row
    [[ $model == $~where ]] || continue
    (( $+rows[$file] )) || files+=( $file )
    rows[$file]+=$(expand $rest)$'\x1f'
  done
  for file in $files; do
    apply $1 $2/$file $3 $4 ${(ps:\x1f:)rows[$file]}
  done
}

function granted {  # PACKAGE PATH...
  # A folder the app was handed through the system's picker is a grant that
  # system_server keeps, and no file of the app's that I could write: naming
  # the folder in its settings isn't access to it. So each one it lacks, of
  # the folders the card has, is noted for `grant` to hand out at the end.
  local grants dir
  grants=$(dev "dumpsys activity permissions")
  for dir in ${@:2}; do
    dev "test -d ${(qq)card}/${(qq)dir}" || continue
    # A line to itself in there, with its target package on the next.
    [[ $grants == *"$(tree $dir) "[^$'\n']#$'\n'[^$'\n']#"targetPkg=$1"$'\n'* ]] && continue
    hey.echo -c green "  $1: $sd/$dir"
    print -r -- "$1 $(tree $dir)" >>$stage/grants.$host
  done
}

function grant {  # (to $host, what `granted` noted)
  # system_server reads its grants once, at boot, and writes them back out
  # from memory whenever one changes, over anything of mine. So mine go in
  # and the thing reboots on the spot, taking my sshd with it. Android reads
  # the file as text as happily as in the binary it writes (abx).
  local file=/data/system/urigrants.xml pkg uri
  local -a lines=()
  [[ -s $stage/grants.$host ]] || return 0
  while read -r pkg uri; do
    lines+=( "  <uri-grant sourceUserId=\"0\" targetUserId=\"0\" sourcePkg=\"com.android.externalstorage\" targetPkg=\"$pkg\" uri=\"$uri\" prefix=\"true\" modeFlags=\"3\" createdTime=\"$(date +%s)000\" />" )
  done <$stage/grants.$host
  rm -f $stage/grants.$host
  hey.echo -c green "  $#lines folder(s) granted, and a reboot for them to count"
  [[ ${HEYDRYRUN:-} ]] && return
  dev "if [ \"\$(head -c 3 $file)\" = ABX ]; then abx2xml $file -; else cat $file; fi 2>/dev/null" >$stage/grants.old
  # Or I'd be writing mine over every grant it has.
  [[ -s $stage/grants.old ]] || ! dev "test -s $file" || { fail "Couldn't read the grants it has"; return 1 }
  # Everything it had but the closing tag, or the one tag it writes when it
  # has nothing; and without an opening one left, there was nothing.
  local -a old=( ${(f)"$(<$stage/grants.old)"} )
  old=( ${${old:#*'</uri-grants>'*}:#*'<uri-grants'[ /]*} )
  [[ ${(F)old} == *'<uri-grants>'* ]] \
    || old=( "<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>" '<uri-grants>' )
  print -rl -- $old $lines '</uri-grants>' >$stage/grants.new
  # Its own name for a half-written one is .new, which it'd delete on sight.
  root "cp -p $file /data/local/hey/urigrants.xml.bak 2>/dev/null; cat >$file.hey \
      && chown system:system $file.hey && chmod 600 $file.hey \
      && chcon u:object_r:system_data_file:s0 $file.hey && mv $file.hey $file && sync" <$stage/grants.new \
    || { fail "Couldn't write them"; return 1 }
  # Let go of all three of the session's fds, or sshd waits on them and I on
  # sshd, until the reboot has taken the connection and there's no telling.
  dev "setsid sh -c 'sleep 2; reboot' </dev/null >/dev/null 2>&1 &"
  hey.echo "  $host is rebooting. Run $hey/root-sshd.sh off its SD card again: $runner."
}

function setup-all {  # NAME HOST...
  # A setup script's whole main: `setup`, which is the script's to define,
  # once for each of its $pkgs a host has, with $pkg and the host's $model
  # $sdk $vol $sd $card to go by.
  setopt local_options extended_glob
  (( $# > 1 )) || hey.abort "No host given"
  hey.requires ssh awk perl
  local said
  failed=
  for host in ${@:2}; do
    # sync.zsh has asked already, and has a heading of its own.
    [[ ${HEYANDROIDSTAGE-} ]] || { rooted; hey.echo -c blue "# $1 on $host" }
    probe || { fail "No SD card in it, and that's where everything goes"; continue }
    said=
    for pkg in $pkgs; do
      installed $pkg || continue
      [[ $said || ! ${HEYANDROIDSTAGE-} ]] || hey.echo $1
      said=1 changed=
      setup
    done
    [[ $said || ${HEYANDROIDSTAGE-} ]] || hey.echo "  Not installed"
    # Under sync.zsh it's the last thing it does, not the last thing I do.
    [[ ${HEYANDROIDSTAGE-} ]] || grant
  done
  [[ ! $failed ]]
}
