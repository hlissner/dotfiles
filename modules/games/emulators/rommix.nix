# modules/games/emulators/rommix.nix
#
# ES-DE plays what's on the NAS. RomMix plays what's in RomM and sends saves and
# playtime back, which is what Argosy and RommDeck do on the handhelds. It finds
# emulators with `command -v`, so whatever ./default.nix put on PATH is all the
# setup it gets; no flatpaks, and nothing it downloads itself.

{ self, lib, config, pkgs, ... }:

with lib;
with self.lib;
let cfg = config.modules.games.emulators.rommix;
    library = config.modules.games.emulators.romsDir;

    # Settings, credentials and logs. The ROM folder is always $ROMMIX_HOME/roms,
    # with no setting of its own, hence the link below.
    root = "${config.home.dataDir}/rommix";

    # It mkdir's the ROM folder at startup and dies on a dangling link. And the
    # Steam half is the same story as ES-DE's wrapper: stay on XWayland so the
    # emulators it starts get steam input.
    rommix = mkWrapper self.packages.rommix ''
      wrapProgram $out/bin/rommix \
        --set ROMMIX_HOME "${root}" \
        --run 'mkdir -p "${cfg.romsDir}"' \
        --run 'if [ -n "$SteamGameId" ]; then unset WAYLAND_DISPLAY; set -- --ozone-platform=x11 "$@"; fi'
    '';
in {
  options.modules.games.emulators.rommix = with types; {
    enable = mkBoolOpt false;
    romsDir = mkOpt str "${config.home.dir}/games";
  };

  config = mkIf cfg.enable {
    assertions = [{
      # That tree is RomM's own library, and RomMix deletes what it uninstalls.
      assertion = library == "" || !(hasPrefix "${library}/" "${cfg.romsDir}/");
      message = "modules.games.emulators.rommix.romsDir can't live in emulators.romsDir (${library})";
    }];

    user.packages = [ rommix ];

    home.dataLink."rommix/roms" = cfg.romsDir;
  };
}
