#!/usr/bin/env zsh
# Configure WatermelonDS on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup melonds HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   The JIT and threaded rendering on, the software renderer at native
#   resolution, states loaded on launch and kept with the saves, saves kept with
#   the ROMs, and both screens used where there are two. Signed in to
#   RetroAchievements, if it wasn't, with hardcore mode off. Its ROM and BIOS
#   folders are sets I've no way to write yet, so those are still mine to pick.
#
#   Only the settings in the table below are mine; whatever else the app has in
#   those files stays as it left it. Safe to re-run: what's already so is left
#   alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

pkgs=( me.magnum.melondualds )
# where|file|type|name|value
settings=(
  '*|${pkg}_preferences.xml|boolean|enable_jit|true'
  '*|${pkg}_preferences.xml|boolean|enable_threaded_rendering|true'
  '*|${pkg}_preferences.xml|string|video_renderer|software'
  '*|${pkg}_preferences.xml|string|video_internal_resolution|1'
  '*|${pkg}_preferences.xml|boolean|auto_load_state_on_launch|true'
  '*|${pkg}_preferences.xml|string|save_state_location|save_dir'
  '*|${pkg}_preferences.xml|boolean|use_rom_dir|true'
  '*|${pkg}_preferences.xml|string|fps_counter_position|hidden'
  '*|${pkg}_preferences.xml|string|github_update_channel|stable_and_prerelease'
  '*|${pkg}_preferences.xml|boolean|ra_hardcore_enabled|false'
  "$dual|\${pkg}_preferences.xml|string|external_display_mode|melon_dual_ds"
)

function setup {
  configure $pkg /data/data/$pkg/shared_prefs 660 prefs ${settings//'${pkg}'/$pkg}
  # Signed in is all the switch it has for them.
  cheevos $pkg /data/data/$pkg/shared_prefs/${pkg}_preferences.xml 660 prefs \
    'string|ra_username|{user}' 'string|ra_token|{token}'
  granted $pkg Roms/nds Bios/nds
}

setup-all WatermelonDS "$@"
