#!/usr/bin/env zsh
# Configure GameNative on my Android handhelds, so I don't have to.
#
# SYNOPSIS:
#   hey .android setup gamenative HOST...
#
# DESCRIPTION:
#   HOST is a handheld I can ssh into as root (see `hey .android sync`, which
#   runs this too).
#
#   No analytics, recommendations, boot ads or AI features, and games kept
#   on the card. Signing in to Steam and GOG is mine to do, and containers
#   stay as it makes them.
#
#   Only the settings in the table below are mine; whatever else the app has
#   in those files stays as it left it. Safe to re-run: what's already so is
#   left alone, and the app is only stopped to be told something new.
#
# ARGUMENTS:
#   * HOST @hosts

source ${0:A:h:h}/_lib.zsh

pkgs=( app.gamenative )
# where|file|type|key|value
settings=(
  '*|PluviaPreferences.preferences_pb|bool|usage_analytics_enabled|false'
  '*|PluviaPreferences.preferences_pb|bool|show_recommendations|false'
  '*|PluviaPreferences.preferences_pb|bool|boot_screen_ads_enabled|false'
  '*|PluviaPreferences.preferences_pb|bool|hide_ai_features|true'
  '*|PluviaPreferences.preferences_pb|bool|use_external_storage|true'
)

function setup {
  configure $pkg /data/data/$pkg/files/datastore 600 datastore $settings
}

setup-all GameNative "$@"
