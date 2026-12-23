#!/usr/bin/env zsh
# Configure Eden on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup eden HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   The handheld's Turnip driver (see _lib.zsh's table), asynchronous shaders, docked mode, no touch overlay, no update checks,
#   and Roms/switch as its game folder, searched all the way down. The
#   nightly, the stable and Eden Duo alike, whichever are installed. Keys and
#   firmware are mine to install.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

pkgs=( dev.eden.eden_emulator.nightly dev.eden.eden_emulator dev.igawa6.edenduo )
# where|file|section|key|value
#
# Qt's idea of an ini: a setting counts only once KEY\default says it isn't
# the default, so each is two rows.
settings=(
  '*|config.ini|Renderer|use_asynchronous_shaders\default|false'
  '*|config.ini|Renderer|use_asynchronous_shaders|true'
  '*|config.ini|System|use_docked_mode\default|false'
  '*|config.ini|System|use_docked_mode|1'
  '*|config.ini|Overlay|show_input_overlay\default|false'
  '*|config.ini|Overlay|show_input_overlay|false'
  '*|config.ini|Android|enable_update_checks\default|false'
  '*|config.ini|Android|enable_update_checks|false'
  '*|config.ini|UI|Paths\gamedirs\size|1'
  '*|config.ini|UI|Paths\gamedirs\1\path|"{tree:Roms/switch}"'
  '*|config.ini|UI|Paths\gamedirs\1\deep_scan\default|false'
  '*|config.ini|UI|Paths\gamedirs\1\deep_scan|true'
)
# where|file|type|name|value
prefs=( '*|${pkg}_preferences.xml|boolean|FirstApplicationLaunch|false' )

function setup {
  local -a turnip=()
  local zip
  if driver; then
    zip=files/gpu_drivers/${driver:t}
    # It keeps the zip it was shown, and installs out of it; the setting is
    # the zip's path, as the app spells its own storage.
    unpack-driver $pkg /data/data/$pkg/files/gpu_driver
    if ! dev "test -f $data/$pkg/$zip"; then
      hey.echo -c green "  $zip"
      [[ ${HEYDRYRUN:-} ]] || write $pkg $data/$pkg/$zip 660 <$driver
    fi
    turnip=(
      '*|config.ini|GpuDriver|driver_path\default|false'
      "*|config.ini|GpuDriver|driver_path|/storage/emulated/0/Android/data/$pkg/$zip"
    )
  fi
  configure $pkg $data/$pkg/files/config 660 'ini=' $settings $turnip
  configure $pkg /data/data/$pkg/shared_prefs 660 prefs ${prefs//'${pkg}'/$pkg}
  granted $pkg Roms/switch
}

setup-all Eden "$@"
