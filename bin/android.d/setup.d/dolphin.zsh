#!/usr/bin/env zsh
# Configure Dolphin on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup dolphin HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   Vulkan at 3x on the handheld's Turnip driver (see _lib.zsh's table), no
#   analytics, no touch overlay, RetroAchievements on (not hardcore) and
#   signed in to, if it wasn't, the built-in controller mapped to a GameCube
#   pad, and Roms/{wii,gc,ngc} as its game folders. Dolphin Duo, where that's installed, gets the same.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

pkgs=( org.dolphinemu.dolphinemu org.dolphinemu.dolphinemu.debug )
# where|file|section|key|value
settings=(
  '*|Dolphin.ini|Analytics|Enabled|False'
  '*|Dolphin.ini|Analytics|PermissionAsked|True'
  '*|Dolphin.ini|General|ISOPaths|3'
  '*|Dolphin.ini|General|ISOPath0|{tree:Roms/wii}'
  '*|Dolphin.ini|General|ISOPath1|{tree:Roms/gc}'
  '*|Dolphin.ini|General|ISOPath2|{tree:Roms/ngc}'
  '*|Dolphin.ini|Android|ShowInputOverlay|False'
  '*|Dolphin.ini|Android|UseBlackBackgrounds|True'
  '*|Dolphin.ini|Core|GFXBackend|Vulkan'
  '*|Dolphin.ini|Core|EnableCheats|True'
  '*|Dolphin.ini|Core|EnableSaveStates|True'
  '*|Dolphin.ini|Core|FallbackRegion|1'
  '*|Dolphin.ini|Core|SIDevice0|6'
  '*|Dolphin.ini|Interface|UsePanicHandlers|False'
  '*|Dolphin.ini|DSP|DSPThread|True'
  '*|GFX.ini|Settings|WaitForShadersBeforeStarting|True'
  '*|GFX.ini|Settings|InternalResolution|3'
  '*|GFX.ini|Settings|ShowFPS|False'
  '*|GFX.ini|Settings|wideScreenHack|True'
  '*|RetroAchievements.ini|Achievements|Enabled|True'
  '*|RetroAchievements.ini|Achievements|ProgressEnabled|True'
  '*|RetroAchievements.ini|Achievements|HardcoreEnabled|False'
  # Retroid's own pad, which is what every one of theirs calls it.
  'Retroid*|GCPadNew.ini|GCPad1|Device|Android/1/Retroid Pocket Controller'
  'Retroid*|GCPadNew.ini|GCPad1|Buttons/A|`Button A`'
  'Retroid*|GCPadNew.ini|GCPad1|Buttons/B|`Button B`'
  'Retroid*|GCPadNew.ini|GCPad1|Buttons/X|`Button X`'
  'Retroid*|GCPadNew.ini|GCPad1|Buttons/Y|`Button Y`'
  'Retroid*|GCPadNew.ini|GCPad1|Buttons/Z|Select'
  'Retroid*|GCPadNew.ini|GCPad1|Buttons/Start|Start'
  'Retroid*|GCPadNew.ini|GCPad1|Main Stick/Up|`Axis 1-`'
  'Retroid*|GCPadNew.ini|GCPad1|Main Stick/Down|`Axis 1+`'
  'Retroid*|GCPadNew.ini|GCPad1|Main Stick/Left|`Axis 0-`'
  'Retroid*|GCPadNew.ini|GCPad1|Main Stick/Right|`Axis 0+`'
  'Retroid*|GCPadNew.ini|GCPad1|C-Stick/Up|`Axis 14-`'
  'Retroid*|GCPadNew.ini|GCPad1|C-Stick/Down|`Axis 14+`'
  'Retroid*|GCPadNew.ini|GCPad1|C-Stick/Left|`Axis 11-`'
  'Retroid*|GCPadNew.ini|GCPad1|C-Stick/Right|`Axis 11+`'
  'Retroid*|GCPadNew.ini|GCPad1|Triggers/L|`Axis 23+`'
  'Retroid*|GCPadNew.ini|GCPad1|Triggers/R|`Axis 22+`'
  'Retroid*|GCPadNew.ini|GCPad1|Triggers/L-Analog|`Button L1`'
  'Retroid*|GCPadNew.ini|GCPad1|Triggers/R-Analog|`Button R1`'
  'Retroid*|GCPadNew.ini|GCPad1|D-Pad/Up|`Axis 16-`'
  'Retroid*|GCPadNew.ini|GCPad1|D-Pad/Down|`Axis 16+`'
  'Retroid*|GCPadNew.ini|GCPad1|D-Pad/Left|`Axis 15-`'
  'Retroid*|GCPadNew.ini|GCPad1|D-Pad/Right|`Axis 15+`'
  'Retroid*|GCPadNew.ini|GCPad1|Options/Always Connected|True'
)

function setup {
  local gpu=/data/data/$pkg/files/GPUDrivers
  local -a turnip=()
  if driver; then
    unpack-driver $pkg $gpu/Extracted "mkdir -p ../Tmp ../FileRedirect"
    turnip=( "*|GFX.ini|Settings|DriverLibName|$driver_lib" )
  fi
  configure $pkg $data/$pkg/files/Config 660 'ini = ' $settings $turnip
  cheevos $pkg $data/$pkg/files/Config/RetroAchievements.ini 660 'ini = ' \
    'Achievements|Username|{user}' 'Achievements|ApiToken|{token}'
  granted $pkg Roms/wii Roms/gc Roms/ngc
}

setup-all Dolphin "$@"
