#!/usr/bin/env zsh
# Configure PPSSPP on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup ppsspp HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   Vulkan at 4x, no touch controls, RetroAchievements on (not hardcore) and
#   signed in to, if it wasn't, the pad mapped (fast-forward on R2, pause on
#   L2), and Roms/psp as where it starts browsing. PPSSPP Duo, where that's
#   installed, gets the same.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

pkgs=( org.ppsspp.ppsspp org.ppsspp.ppssppduo )
# where|file|section|key|value
settings=(
  '*|ppsspp.ini|General|FirstRun|False'
  '*|ppsspp.ini|General|CurrentDirectory|{tree:Roms/psp}/document/{vol}%3ARoms%2Fpsp'
  '*|ppsspp.ini|General|IgnoreBadMemAccess|True'
  '*|ppsspp.ini|General|DiscordRichPresence|False'
  '*|ppsspp.ini|General|UISound|False'
  '*|ppsspp.ini|General|AutoLoadSaveState|2'
  '*|ppsspp.ini|General|AskForExitConfirmationAfterSeconds|300'
  '*|ppsspp.ini|Graphics|GraphicsBackend|3 (VULKAN)'
  '*|ppsspp.ini|Graphics|InternalResolution|4'
  '*|ppsspp.ini|Graphics|AnisotropyLevel|4'
  '*|ppsspp.ini|Graphics|TexScalingLevel|1'
  '*|ppsspp.ini|Control|HapticFeedback|False'
  '*|ppsspp.ini|Control|ShowTouchControls|False'
  '*|ppsspp.ini|SystemParam|ButtonPreference|1'
  '*|ppsspp.ini|Achievements|AchievementsEnable|True'
  '*|ppsspp.ini|Achievements|AchievementsChallengeMode|False'
  # DEVICE-KEYCODE, device 10 being the first pad.
  '*|controls.ini|ControlMapping|Up|10-4033,10-19'
  '*|controls.ini|ControlMapping|Down|10-4032,10-20'
  '*|controls.ini|ControlMapping|Left|10-4031,10-21'
  '*|controls.ini|ControlMapping|Right|10-4030,10-22'
  '*|controls.ini|ControlMapping|Circle|10-96'
  '*|controls.ini|ControlMapping|Cross|10-97'
  '*|controls.ini|ControlMapping|Square|10-100'
  '*|controls.ini|ControlMapping|Triangle|10-99'
  '*|controls.ini|ControlMapping|Start|10-108'
  '*|controls.ini|ControlMapping|Select|10-109'
  '*|controls.ini|ControlMapping|L|10-102'
  '*|controls.ini|ControlMapping|R|10-103'
  '*|controls.ini|ControlMapping|An.Up|10-4003'
  '*|controls.ini|ControlMapping|An.Down|10-4002'
  '*|controls.ini|ControlMapping|An.Left|10-4001'
  '*|controls.ini|ControlMapping|An.Right|10-4000'
  '*|controls.ini|ControlMapping|Fast-forward|10-4036,10-105,10-4044'
  '*|controls.ini|ControlMapping|Pause|10-4034,10-104,10-4046'
)

function setup {
  local sys=$data/$pkg/files/PSP/SYSTEM token=ppsspp_retroachievements.dat
  configure $pkg $sys 660 'ini = ' $settings
  # Its token it keeps out of the ini, people being forever asked to post
  # theirs: a file to itself beside it, and nothing in it but the token.
  if ! dev "test -s $sys/$token" && ra-login; then
    hey.echo -c green "  $token: (a token)"
    print -rn -- $ra_token | write $pkg $sys/$token 660 && changed=1
    apply $pkg $sys/ppsspp.ini 660 'ini = ' "Achievements|AchievementsUserName|$ra_user"
  fi
  granted $pkg Roms/psp
}

setup-all PPSSPP "$@"
