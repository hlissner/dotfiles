#!/usr/bin/env zsh
# Configure Argosy on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup argosy HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   Grants it what its setup won't finish without, points it at Bios/ and
#   Roms/ on the card and gives it my RomM server's address. Signing in to
#   that is mine to do. RetroAchievements it's signed in to, if it wasn't,
#   and its own cores start a game in casual mode without asking. Which
#   emulator runs which platform lives in a database, and stays mine too.
#
#   Leaves Cocoon's Interfacing icon pack in Download/icons/ on the card, if
#   there's no such folder yet: an icon, a hero and a logo per platform, for
#   the folders below to wear. Mine to rearrange after that.
#
#   Once I've signed in and it has synced, its home is the Custom Grid, with
#   what the tables below say on its first page: Continue and RetroAchievements
#   down the left, a smart folder per platform I play on that handheld beside
#   them, and a column of apps at the far end, or in the app bar where there's
#   a second screen to have one. Only what's missing is put there, and only
#   into cells that are free: a tile I've moved, restyled or replaced stays as
#   I left it, and one I've deleted comes back. Which platforms a folder of
#   mine holds is kept up to date all the same, OTHER's being whichever no
#   other folder on the grid has claimed.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

pkgs=( com.nendo.argosy )
# where|file|type|key|value
settings=(
  # With the slash: it adds one, and then mine is forever a change to make.
  '*|settings.preferences_pb|string|romm_url|https://romm.home.lissner.net/'
  '*|settings.preferences_pb|string|rom_storage_path|{sd}/Roms'
  '*|settings.preferences_pb|bool|rom_storage_path_confirmed|true'
  '*|settings.preferences_pb|string|custom_bios_path|{sd}/Bios'
  '*|settings.preferences_pb|string|gamenative_sync_dir_steam|{sd}/Roms/steam'
  '*|settings.preferences_pb|string|gamenative_sync_dir_gog|{sd}/Roms/gog'
  '*|settings.preferences_pb|bool|save_sync_answered|true'
  '*|settings.preferences_pb|bool|save_sync_enabled|true'
  '*|settings.preferences_pb|bool|builtin_libretro_enabled|false'
  '*|settings.preferences_pb|string|builtin_default_to_hardcore_mode|casual'
  '*|settings.preferences_pb|bool|box_art_cache_enabled|false'
  '*|settings.preferences_pb|string|ui_scale_step|LARGE'
  '*|settings.preferences_pb|bool|compact_footer|true'
  '*|settings.preferences_pb|bool|input_tour_seen|true'
  '*|settings.preferences_pb|bool|live_wallpaper_offered|true'
)

# Silk Pod, Cocoon's theme store, and the one pack of its I'm after. No Cocoon
# on these; its site's Download button asks the same of the same place.
silk=https://silk-pod-api.smokingteargas.workers.dev
pack=interfacing-icon-pack-c90ecb

# name|icon|platform...
#
# The smart folders there are to choose from. Icon: one of the pack's, or
# nothing for the mosaic it draws by itself. Platforms: globs for its slugs,
# since their ids are RomM's to hand out. None at all is the folder for
# whatever the rest of the grid leaves over.
folders=(
  # Its picker has no word for GameNative's games. Its database does: each
  # store is a platform like any other, with an id below zero.
  'PC|steam|win steam gog epic amazon'
  'PS1|psx|psx'
  'PS2|ps2|ps2'
  'PS3|ps3|ps3'
  'PSP|psp|psp'
  'PSVITA|psvita|psvita'
  'SWITCH|switch|switch'
  'GC|gc|ngc'
  'DC|dreamcast|dc'
  # All of Sega but the Dreamcast, which gets its own wherever this one is.
  'SEGA|genesis|sms genesis saturn gamegear segacd sega32 sg1000'
  'XBOX||xbox'
  '3DS|n3ds|3ds'
  'NDS|nds|nds'
  'GBA|gba|gba'
  'SNES|snes|snes'
  'OTHER||'
)

# where|folder...
#
# Which of them each handheld gets, three to a row. Where: a pattern for
# ro.product.model, the first to match. No Peanuts folder on the Odin: what
# Peanuts Native can run is a flag on a game, and a folder's rule can't ask.
grids=(
  '*Pocket 6*|PC PSP PSVITA PS1 PS2 SWITCH OTHER'
  '*Nova*|PC PS1 PS2 PS3 SEGA GC DC XBOX OTHER'
  '*Duo*|PC 3DS NDS GBA SNES GC PSP'
  '*Odin*|PC PSP PSVITA PS1 PS2 PS3 SWITCH OTHER'
)

# The apps I'd leave it for. With two screens they go in the bar on the
# second; with one, down the last column of the grid.
dual='*Duo*'
bar=( com.android.settings dev.imranr.obtainium com.limelight app.gamenative com.android.chrome )
column=( com.limelight app.gamenative dev.imranr.obtainium )
# Its "Fill" is as many square cells as three rows of them leave room for,
# and it tells nobody how many that came to. Seven on the 6's 16:9; a guess
# for the rest, until they're here.
columns=7

function icons-stage {
  # The pack as Cocoon wants it is a dir per platform, each with the same
  # three file names in it: no use to a file picker that shows me names. So
  # flat, by platform, in $stage/icons: the icons, and heroes/ and logos/.
  local zip=$cache/icons/$pack.zip src=$stage/pack/assets/smart_folders/$pack/smart_folders
  local kind dir f
  local -A where=( icon . hero heroes logo logos )
  hey.requires unzip
  hey.fetch $zip $silk/assets/$pack/download || return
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

function icons {
  # Only if the folder's missing, never brought up to date: what's in it is
  # mine to rename and throw out, and the folders point at the files.
  local dest=$card/Download/icons
  dev "test -d $dest" && return
  hey.echo -c green "  $sd/Download/icons"
  # Whole or not at all, or half a pack passes for one ever after.
  [[ ${HEYDRYRUN:-} ]] || { icons-stage && tar c -C $stage/icons . \
    | root "rm -rf $dest.part && mkdir -p $dest.part && tar x -o -C $dest.part && mv $dest.part $dest" } \
    || fail "Couldn't put them there"
}

function layout {  # FILE
  # One key holds every layout's settings, as JSON. Only which of them is
  # picked is mine; the rest of it goes back as it was.
  local now new
  now=$(dev "cat ${(qq)1} 2>/dev/null" | read-datastore home_layout_config)
  [[ $(jq -r '.selected? // empty' <<<$now 2>/dev/null) == CUSTOM_GRID ]] && return
  new=$(jq -c '.selected = "CUSTOM_GRID"' <<<${now:-"{}"} 2>/dev/null) || new='{"selected":"CUSTOM_GRID"}'
  apply $pkg $1 600 datastore "string|home_layout_config|$new"
}

function tile {  # TYPE KEY ICON PLATFORMS COLUMN ROW WIDTH HEIGHT -> a row of SQL
  local -a slugs=( ${=4} )
  local icon=null
  [[ $3 ]] && icon="'$sd/Download/icons/$3.png'"
  print -r -- "('$1', '$2', $icon, '[${(j:,:)${(@qqq)slugs}}]', $5, $6, $7, $8)"
}

function grid {  # OWNER
  # A row per tile in home_tiles, anchored at its top left cell. A smart
  # folder's rule and looks are JSON in a column of it, and the rule names its
  # platforms by id. Run whole or not at all, and not at all on a dry run.
  local row where list name line i=0
  local -a want=() have=() lines=()
  local -A icon=() slugs=()
  for row in $folders; do
    IFS='|' read -r name line list <<<$row
    icon[$name]=$line slugs[$name]=$list
  done
  for row in $grids; do
    IFS='|' read -r where list <<<$row
    [[ $model == $~where ]] && break
    list=
  done
  sqlite || { hey.echo "  No sqlite3 on it to lay out its grid with; after the next sync"; return }
  # The same two in the same place on every one of them.
  want+=( "$(tile FEATURE CONTINUE '' '' 0 0 2 1)" "$(tile FEATURE RA_SUMMARY '' '' 0 1 2 2)" )
  for name in ${=list}; do
    (( $+icon[$name] )) || hey.abort "No such folder as $name"
    want+=( "$(tile FOLDER $name "$icon[$name]" "$slugs[$name]" $(( 2 + i % 3 )) $(( i / 3 )) 1 1)" )
    (( i++ ))
  done
  if [[ $model != $~dual ]]; then
    # One that isn't installed would be a hole until it is. Next time, then.
    have=( ${${(f)"$(dev "pm list packages")"}#package:} )
    i=0
    for name in $column; do
      (( $have[(Ie)$name] )) && want+=( "$(tile APP $name '' '' $(( columns - 1 )) $i 1 1)" )
      (( i++ ))
    done
  fi
  lines=( ${(f)"$({
    print -r -- ".timeout 5000"
    print -r -- "begin immediate;"
    print -r -- "create temp table arg as select $1 as owner;"
    print -r -- "create temp table want (type, key, icon, slugs, c, r, w, h);"
    print -r -- "insert into want values ${(j:, :)want};"
    cat <<'EOF'
-- The first page of the paged grid, as whoever's signed in sees it. A tile
-- from before there was an account has no owner, and is everybody's.
create temp view mine as
  select *, case when targetType = 'FOLDER' and json_valid(featureConfig)
                 then lower(json_extract(featureConfig, '$.name')) end as folder
  from home_tiles
  where gridKind = 'PAGED' and parentTileId is null
    and (ownerUserId is null or ownerUserId = (select owner from arg));

alter table want add column ids;
update want set ids = (
  select json_group_array(id) from (
    select p.id from platforms p, json_each(want.slugs) s where p.slug glob s.value
    group by p.id order by p.id));

-- A folder of mine that's there keeps its place and its looks, not its list.
update home_tiles set featureConfig = json_set(featureConfig, '$.rule.platformIds', json(w.ids))
  from want w
  where w.type = 'FOLDER' and w.ids != '[]'
    and home_tiles.id in (select id from mine where folder = lower(w.key))
    and json_type(featureConfig, '$.rule') = 'object'
    and json_extract(featureConfig, '$.rule.platformIds') is not w.ids
  returning '+' || json_extract(featureConfig, '$.name') || ': platforms '
    || json_extract(featureConfig, '$.rule.platformIds');

delete from want where exists (
  select 1 from mine t where t.targetType = want.type and case want.type
    when 'APP' then t.packageName = want.key
    when 'FEATURE' then t.featureKind = want.key
    else t.folder = lower(want.key) end);
-- No ids is no filter at all, and a folder of everything.
delete from want where type = 'FOLDER' and slugs != '[]' and ids = '[]'
  returning '!' || key || ': no such platform in its library yet';
delete from want where exists (
  select 1 from mine t where t.pageIndex = 0
    and t.columnIndex < want.c + want.w and want.c < t.columnIndex + t.columnSpan
    and t.rowIndex < want.r + want.h and want.r < t.rowIndex + t.rowSpan)
  returning '!' || key || ': something else is where it goes';

insert into home_tiles (ownerUserId, gridKind, pageIndex, coverScale, columnIndex, rowIndex,
    columnSpan, rowSpan, targetType, packageName, featureKind, featureConfig, createdAt)
  select (select owner from arg), 'PAGED', 0, 'CROP', c, r, w, h, type,
    case type when 'APP' then key end,
    case type when 'FEATURE' then key end,
    case type
      when 'FEATURE' then '{"downloadedOnly":true,"neverPlayed":false,"platformIds":[],"genres":[]}'
      when 'FOLDER' then json_patch(
        json_object('name', key, 'rule', json_object(
          'source', 'PLAYABLE', 'platformIds', json(ids), 'genres', json('[]'), 'series', json('[]'),
          'sort', 'TITLE', 'sortDescending', json('false'))),
        case when icon is null then '{}' else json_object('appearance', json_object(
          'cover', 'IMAGE', 'coverSource', json_object('imageSource', 'FILE', 'path', icon),
          'coverOutline', json_object('enabled', json('false'), 'width', 'MEDIUM', 'color', 'WHITE'),
          'showName', json('true'), 'backdrop', 'NONE', 'accent', 'THEME', 'memberSize', 'MEDIUM')) end)
    end,
    cast(strftime('%s', 'now') as integer) * 1000
  from want where true
  returning '+' || coalesce(packageName, featureKind, json_extract(featureConfig, '$.name'))
    || ' at ' || columnIndex || ',' || rowIndex;

-- Last, when every other folder has said what's its. Mine or one I made.
update home_tiles set featureConfig = json_set(featureConfig, '$.rule.platformIds', json(o.ids))
  from (select json_group_array(id) as ids from (
          select id from platforms where id not in (
            select e.value from mine t, json_each(t.featureConfig, '$.rule.platformIds') e
            where t.folder != 'other')
          order by id)) o
  where home_tiles.id in (select id from mine where folder = 'other')
    and o.ids != '[]' and json_type(featureConfig, '$.rule') = 'object'
    and json_extract(featureConfig, '$.rule.platformIds') is not o.ids
  returning '+' || json_extract(featureConfig, '$.name') || ': platforms '
    || json_extract(featureConfig, '$.rule.platformIds');
EOF
    [[ ${HEYDRYRUN:-} ]] && print -r -- "rollback;" || print -r -- "commit;"
  } | sql $pkg alauncher.db 2>$stage/sql.err || print -r -- "?")"} )
  if (( $lines[(Ie)?] )); then
    fail "Couldn't lay out its grid: ${"$(<$stage/sql.err)":-sqlite3 wouldn't say why}"
    return 1
  fi
  for line in $lines; do
    [[ $line == +* ]] && { hey.echo -c green "  grid: ${line#+}"; changed=1 } || hey.echo "  grid: ${line#!}"
  done
  # It read its tiles when it started, and it's the launcher: it'll be back.
  [[ ${HEYDRYRUN:-} || ! ${(M)lines:#+*} ]] || dev "am force-stop $pkg"
}

function setup {
  local dir=/data/data/$pkg/files/datastore owner
  local -a rows=( $settings )
  allow $pkg MANAGE_EXTERNAL_STORAGE GET_USAGE_STATS
  notify $pkg
  icons
  dev "cat $dir/settings.preferences_pb 2>/dev/null" >$stage/settings.pb
  # Only while it has none: which apps, and in what order, is mine after that.
  [[ $model == $~dual && ! $(read-datastore secondary_home_apps <$stage/settings.pb) ]] \
    && rows+=( "*|settings.preferences_pb|string|secondary_home_apps|${(j:,:)bar}" )
  configure $pkg $dir 600 datastore $rows
  # Its home is each account's own, and there's no folder for a platform it
  # hasn't heard of from RomM.
  owner=$(read-datastore romm_user_id <$stage/settings.pb)
  # Each RomM account's own as well, once there is one. Until then it goes
  # with everything else, and the first account to sign in takes it along.
  cheevos $pkg $dir/${${owner:+account_$owner}:-settings}.preferences_pb 600 datastore \
    'string|ra_username|{user}' 'string|ra_token|{token}'
  [[ $owner ]] || { hey.echo "  Its home grid waits for me to sign in to RomM"; return }
  hey.requires jq
  grid $owner
  layout $dir/account_$owner.preferences_pb
}

setup-all Argosy "$@"
