#!/usr/bin/env zsh
# Configure Vita3K Plus on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup vita3k HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   Past its first-run wizard, Vulkan at 2x with the accurate renderer, and
#   the performance overlay on, on the handheld's Turnip driver (see
#   _lib.zsh's table). Firmware is mine to install.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

pkgs=( org.vita3kplus.emulator )
# where|file|section|key|value. YAML, of which I only know the top level.
settings=(
  '*|config.yml||initial-setup|false'
  '*|config.yml||backend-renderer|Vulkan'
  '*|config.yml||high-accuracy|true'
  '*|config.yml||resolution-multiplier|2'
  '*|config.yml||screen-filter|Bilinear'
  '*|config.yml||memory-mapping|page-table'
  '*|config.yml||async-pipeline-compilation|false'
  '*|config.yml||sys-button|1'
  '*|config.yml||performance-overlay|true'
)
# where|file|type|name|value
prefs=( '*|vita3k_app.xml|boolean|initial_setup_completed|true' )

function setup {
  local -a turnip=()
  if driver; then
    # What it leaves beside a driver it installed itself, and looks for.
    unpack-driver $pkg /data/data/$pkg/files/driver/${driver:t:r} "echo $driver_lib >driver_name.txt && mkdir file_redirect"
    turnip=( "*|config.yml||custom-driver-name|${driver:t:r}" )
  fi
  configure $pkg $data/$pkg/files 660 'ini: ' $settings $turnip
  configure $pkg /data/data/$pkg/shared_prefs 660 prefs $prefs
}

setup-all "Vita3K Plus" "$@"
