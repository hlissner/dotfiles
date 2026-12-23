#!/usr/bin/env zsh
# Configure ARMSX1 on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup armsx1 HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   Past its setup, the red OLED theme without the boot logo or any of its
#   music, the face buttons mapped, 4x with nearest-neighbour textures, and
#   Roms/ps1 as its game folder. The BIOS is mine to pick: it copies the one
#   I show it. So is the Turnip driver, which it keeps in a blob of JSON with
#   everything else.
#
#   RetroAchievements are on, and signing in to them is mine to do as well:
#   it locks its token up with a key from Android's keystore, which never
#   leaves the handheld to lock one up here. There's no hardcore mode to turn
#   off; its core has it wired shut.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

# ARMSX2's front end around another core, down to the name of its prefs.
pkgs=( com.nanodata.armsx )
# where|file|type|name|value
settings=(
  '*|ARMSX2.xml|boolean|setupComplete|true'
  '*|ARMSX2.xml|string|ui.theme.mode|Red'
  '*|ARMSX2.xml|boolean|ui.theme.oledBase|true'
  '*|ARMSX2.xml|boolean|ui.bootLogo|false'
  '*|ARMSX2.xml|boolean|ui.libraryMusic|false'
  '*|ARMSX2.xml|boolean|ui.bigPicture.music|false'
  '*|ARMSX2.xml|boolean|pauseMusic.enabled|false'
  # Android keycodes: BUTTON_A is 96, and so on up.
  '*|ARMSX2.xml|int|pad.map.circle|96'
  '*|ARMSX2.xml|int|pad.map.cross|97'
  '*|ARMSX2.xml|int|pad.map.triangle|99'
  '*|ARMSX2.xml|int|pad.map.square|100'
  # JSON in XML, slashes escaped the way it writes them itself.
  '*|ARMSX2.xml|string|romsDirs|["content:\/\/com.android.externalstorage.documents\/tree\/{vol}%3ARoms%2Fps1"]'
  '*|swan-ra.xml|int|option.enabled|1'
)
# where|file|section|key|value
#
# The core's own, which is TOML, and near enough to an ini. It indents its
# keys, and the indent is part of the name as far as merge-ini can tell.
core=(
  '*|settings.global.toml|video|    internal_scale|4'
  '*|settings.global.toml|video|    texture_filter|"nearest"'
)

function setup {
  configure $pkg /data/data/$pkg/shared_prefs 660 prefs $settings
  configure $pkg /data/data/$pkg/files 600 'ini = ' $core
  granted $pkg Roms/ps1 Bios/ps1
}

setup-all ARMSX1 "$@"
