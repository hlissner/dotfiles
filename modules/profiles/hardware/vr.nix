# modules/profiles/hardware/vr.nix
#
# ALVR ports: udp/9943-9944
# SteamVR ports: udp/9944

{ self, lib, options, config, ... }:

with lib;
with self.lib;
mkIf (elem "vr" config.modules.profiles.hardware) {
  programs.alvr = {
    enable = true;
    openFirewall = true;
  };

  # ALVR registers its driver from outside Steam's sandbox, and SteamVR looks
  # for it from inside.
  modules.games.steam.dirs = map (n: "${config.home.configDir}/${n}") [ "openvr" "alvr" ];
}
