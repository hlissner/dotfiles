#!/usr/bin/env zsh
# Configure ARMSX2 on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup armsx2 HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   Past its setup, the red OLED theme without the boot logo or the music,
#   states saved on the way out and loaded on the way in, the pad mapped, and
#   Roms/ps2 as its game folder. Signed in to RetroAchievements, if it wasn't;
#   hardcore mode is off until I say otherwise. The BIOS is mine to pick.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

pkgs=( com.armsx2 )
# where|file|type|name|value
settings=(
  '*|ARMSX2.xml|boolean|setupComplete|true'
  '*|ARMSX2.xml|string|ui.theme.mode|Red'
  '*|ARMSX2.xml|boolean|ui.theme.oledBase|true'
  '*|ARMSX2.xml|boolean|ui.bootLogo|false'
  '*|ARMSX2.xml|boolean|ui.libraryMusic|false'
  '*|ARMSX2.xml|boolean|ui.library.showRecents|false'
  '*|ARMSX2.xml|boolean|pauseMusic.enabled|false'
  '*|ARMSX2.xml|boolean|autoLoadOnBoot|true'
  '*|ARMSX2.xml|boolean|autoSaveOnExit|true'
  '*|ARMSX2.xml|boolean|pad.rumble.enabled|true'
  # Android keycodes: BUTTON_A is 96, and so on up.
  '*|ARMSX2.xml|int|pad.map.circle|96'
  '*|ARMSX2.xml|int|pad.map.cross|97'
  '*|ARMSX2.xml|int|pad.map.triangle|99'
  '*|ARMSX2.xml|int|pad.map.square|100'
  '*|ARMSX2.xml|int|pad.map.l2|102'
  '*|ARMSX2.xml|int|pad.map.r2|103'
  '*|ARMSX2.xml|int|pad.map.l1|104'
  '*|ARMSX2.xml|int|pad.map.r1|105'
  # JSON in XML, slashes escaped the way it writes them itself.
  '*|ARMSX2.xml|string|romsDirs|["content:\/\/com.android.externalstorage.documents\/tree\/{vol}%3ARoms%2Fps2"]'
)

function setup {
  configure $pkg /data/data/$pkg/shared_prefs 660 prefs $settings
  # The one ini of PCSX2's it reads its login from, in the data folder, which
  # is here unless I've picked it another. Hardcore is a field of the JSON it
  # keeps the rest of its settings in, and off unless I've been in there.
  cheevos $pkg $data/$pkg/files/achievements.ini 660 'ini = ' \
    'Achievements|Username|{user}' 'Achievements|Token|{token}'
  granted $pkg Roms/ps2 Bios/ps2
}

setup-all ARMSX2 "$@"
