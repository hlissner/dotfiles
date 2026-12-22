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
    switch2 = config.modules.games.emulators.systems ? switch2;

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
        --run 'if [ -n "$SteamGameId" ]; then unset WAYLAND_DISPLAY; set -- --ozone-platform=x11 "$@"; fi' \
        ${optionalString switch2 "--prefix PATH : ${eglantine}/bin"}
    '';

    # Its registry (0.27.0) has one Switch 2 emulator, Eglantine, and no way to
    # add another. Lichii is Eglantine's fork: same flags, same NAND tree. So
    # here it answers to its parent's name, and so does its data dir (below),
    # or RomMix syncs saves out of a folder nothing writes to. It'll only ever
    # hand over a .nup, mind.
    eglantine = pkgs.runCommand "eglantine-is-lichii" {} ''
      mkdir -p $out/bin
      ln -s ${getExe self.packages.lichii} $out/bin/eglantine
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
    modules.games.sunshine.apps.RomMix = {
      cmd = "${rommix}/bin/rommix";
      appId = "rommix";
      # Upstream has an icon and no poster, so the one is made of the other.
      image = pkgs.runCommand "rommix-cover.png" { nativeBuildInputs = [ pkgs.imagemagick ]; } ''
        magick -size 600x900 gradient:'#1b2436-#0b0e15' \
          \( ${self.packages.rommix}/share/icons/hicolor/512x512/apps/rommix.png -resize 360x360 \) \
          -gravity center -geometry +0-100 -composite \
          -font ${pkgs.dejavu_fonts}/share/fonts/truetype/DejaVuSans-Bold.ttf -pointsize 68 -fill white \
          -annotate +0+180 RomMix -depth 8 $out
      '';
    };
    modules.games.steam.dirs = [
      root cfg.romsDir
      "${config.home.configDir}/rommix"
      "${config.home.dataDir}/eglantine"
    ];

    home.dataLink = { "rommix/roms" = cfg.romsDir; }
      // optionalAttrs switch2 { "eglantine" = "${config.home.dataDir}/lichii"; };
  };
}
