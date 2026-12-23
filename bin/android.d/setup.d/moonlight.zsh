#!/usr/bin/env zsh
# Configure Moonlight on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup moonlight HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   Small icons, the host's settings optimised for streaming, frames paced
#   for latency, and no on-screen controls. Artemis, where that's installed,
#   gets the same. Pairing with udon is mine to do.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

pkgs=( com.limelight com.limelight.noir )
# where|file|type|name|value
settings=(
  '*|${pkg}_preferences.xml|boolean|checkbox_small_icon_mode|true'
  '*|${pkg}_preferences.xml|boolean|checkbox_enable_sops|true'
  '*|${pkg}_preferences.xml|boolean|checkbox_show_onscreen_controls|false'
  '*|${pkg}_preferences.xml|string|frame_pacing|latency'
  # What its panel and its radio are good for; the others keep their own.
  '*Pocket 6*|${pkg}_preferences.xml|string|list_resolution|1920x1080'
  '*Pocket 6*|${pkg}_preferences.xml|string|list_fps|120'
  '*Pocket 6*|${pkg}_preferences.xml|boolean|checkbox_unlock_fps|true'
  '*Pocket 6*|${pkg}_preferences.xml|int|seekbar_bitrate_kbps|107000'
)

function setup {
  configure $pkg /data/data/$pkg/shared_prefs 660 prefs ${settings//'${pkg}'/$pkg}
}

setup-all Moonlight "$@"
