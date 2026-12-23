#!/usr/bin/env zsh
# Configure Azahar on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup azahar HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   Keeps its data in Azahar/ on the card, which is where its own settings
#   then live, and so past me until I've read one. Azahar RF and Azahar
#   proper alike, whichever is installed.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

pkgs=( io.github.rfandango.azahar org.azahar_emu.azahar )
# where|file|type|name|value
settings=( '*|${pkg}_preferences.xml|string|CITRA_DIRECTORY|{tree:Azahar}' )

function setup {
  configure $pkg /data/data/$pkg/shared_prefs 660 prefs ${settings//'${pkg}'/$pkg}
  granted $pkg Azahar
}

setup-all Azahar "$@"
