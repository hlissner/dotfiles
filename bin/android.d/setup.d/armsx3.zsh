#!/usr/bin/env zsh
# Configure ARMSX3 on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup armsx3 HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   Past its setup, the red OLED theme without the boot logo or the music,
#   the face buttons mapped, and Roms/ps3 as its game folder. The firmware is
#   mine to install. No RetroAchievements: its screens for them came along
#   with the front end, and there's nothing behind them, PS3 being a console
#   RetroAchievements has no sets for.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

# ARMSX2's front end around RPCS3, down to the name of its prefs.
pkgs=( com.armsx3 )
# where|file|type|name|value
settings=(
  '*|ARMSX2.xml|boolean|setupComplete|true'
  '*|ARMSX2.xml|string|ui.theme.mode|Red'
  '*|ARMSX2.xml|boolean|ui.theme.oledBase|true'
  '*|ARMSX2.xml|boolean|ui.bootLogo|false'
  '*|ARMSX2.xml|boolean|ui.libraryMusic|false'
  '*|ARMSX2.xml|boolean|pauseMusic.enabled|false'
  # Android keycodes: BUTTON_A is 96, and so on up.
  '*|ARMSX2.xml|int|pad.map.circle|96'
  '*|ARMSX2.xml|int|pad.map.cross|97'
  '*|ARMSX2.xml|int|pad.map.triangle|99'
  '*|ARMSX2.xml|int|pad.map.square|100'
  # JSON in XML, slashes escaped the way it writes them itself.
  '*|ARMSX2.xml|string|romsDirs|["content:\/\/com.android.externalstorage.documents\/tree\/{vol}%3ARoms%2Fps3"]'
  # And again where RPCS3 can find it, which has no idea what a tree is.
  '*|armsx3_saf_trees.xml|string|t0|{tree:Roms/ps3}'
)

function setup {
  configure $pkg /data/data/$pkg/shared_prefs 660 prefs $settings
  granted $pkg Roms/ps3
}

setup-all ARMSX3 "$@"
