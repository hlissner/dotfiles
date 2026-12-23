#!/usr/bin/env zsh
# Configure RetroArch on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup retroarch HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   Points it at Bios/ and Roms/ on the card, which it reads as plain paths
#   and so needs all-files access for, and turns on RetroAchievements, less
#   its hardcore mode. Signs it in to that too, if it isn't: with a token, so
#   it's here I'm asked for the password, and the handheld never sees it.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

pkgs=( com.retroarch.aarch64 )
# where|file|section|key|value (see _lib.zsh's `configure`)
settings=(
  '*|retroarch.cfg||system_directory|"{sd}/Bios"'
  '*|retroarch.cfg||rgui_browser_directory|"{sd}/Roms"'
  '*|retroarch.cfg||cheevos_enable|"true"'
  '*|retroarch.cfg||cheevos_hardcore_mode_enable|"false"'
  # B backs out and A confirms, as printed on the buttons.
  '*|retroarch.cfg||menu_swap_ok_cancel_buttons|"true"'
  '*|retroarch.cfg||menu_scale_factor|"0.750000"'
)

function setup {
  allow $pkg MANAGE_EXTERNAL_STORAGE
  configure $pkg $data/$pkg/files 660 'ini = ' $settings
  cheevos $pkg $data/$pkg/files/retroarch.cfg 660 'ini = ' \
    '|cheevos_username|"{user}"' '|cheevos_token|"{token}"'
}

setup-all RetroArch "$@"
