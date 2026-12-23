#!/usr/bin/env zsh
# Configure Flycast on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup flycast HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   Vulkan at 1440p and widescreen over VGA, a US console, box art fetched,
#   RetroAchievements on (not hardcore) and signed in to, if it wasn't, and
#   Roms/dc as its game folder.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

pkgs=( com.flycast.emulator )
# where|file|section|key|value
settings=(
  '*|emu.cfg|config|Dreamcast.ContentPath|{tree:Roms/dc}'
  '*|emu.cfg|config|Dreamcast.Region|1'
  '*|emu.cfg|config|Dreamcast.Language|1'
  '*|emu.cfg|config|Dreamcast.Broadcast|0'
  '*|emu.cfg|config|Dreamcast.Cable|3'
  '*|emu.cfg|config|pvr.rend|4'
  '*|emu.cfg|config|rend.Resolution|1440'
  '*|emu.cfg|config|rend.WideScreen|yes'
  '*|emu.cfg|config|rend.ShowFPS|no'
  '*|emu.cfg|config|FetchBoxart|yes'
  '*|emu.cfg|config|BoxartDisplayMode|yes'
  '*|emu.cfg|achievements|Enabled|yes'
  '*|emu.cfg|achievements|HardcoreMode|no'
)

function setup {
  configure $pkg $data/$pkg/files 660 'ini = ' $settings
  cheevos $pkg $data/$pkg/files/emu.cfg 660 'ini = ' \
    'achievements|UserName|{user}' 'achievements|Token|{token}'
  granted $pkg Roms/dc Bios/dc
}

setup-all Flycast "$@"
