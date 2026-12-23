#!/usr/bin/env zsh
# Configure DuckStation on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup duckstation HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   5x with nearest-neighbour textures and the widescreen hack, fast boot,
#   a state saved on the way out, and RetroAchievements on (not hardcore).
#   Signing in to those is still mine to do: the token it keeps is encrypted
#   with a key it makes of the device, and how is its secret on Android. Its game folders are a set I've no way
#   to write yet, so those are still mine to add.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

pkgs=( com.github.stenzek.duckstation )
# where|file|type|name|value
settings=(
  '*|${pkg}_preferences.xml|string|GPU/Renderer|Automatic'
  '*|${pkg}_preferences.xml|string|GPU/ResolutionScale|5'
  '*|${pkg}_preferences.xml|string|GPU/TextureFilter|Nearest'
  '*|${pkg}_preferences.xml|boolean|GPU/WidescreenHack|true'
  '*|${pkg}_preferences.xml|boolean|GPU/PGXPEnable|false'
  '*|${pkg}_preferences.xml|string|Display/AspectRatio|Auto (Game Native)'
  '*|${pkg}_preferences.xml|string|Display/Scaling|BilinearSmooth'
  '*|${pkg}_preferences.xml|boolean|Display/ShowFPS|false'
  '*|${pkg}_preferences.xml|boolean|BIOS/PatchFastBoot|true'
  '*|${pkg}_preferences.xml|boolean|Main/SaveStateOnExit|true'
  '*|${pkg}_preferences.xml|boolean|Main/ConfirmPowerOff|true'
  '*|${pkg}_preferences.xml|boolean|Cheevos/Enabled|true'
  '*|${pkg}_preferences.xml|boolean|Cheevos/ChallengeMode|false'
)

function setup {
  configure $pkg /data/data/$pkg/shared_prefs 660 prefs ${settings//'${pkg}'/$pkg}
}

setup-all DuckStation "$@"
