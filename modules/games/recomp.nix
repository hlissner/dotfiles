# modules/games/recomp.nix --- RecompLauncher

{ self, lib, config, options, pkgs, ... }:

with lib;
with self.lib;
let cfg = config.modules.games.recomp;
    pkg = pkgs.recomplauncher;
in {
  options.modules.games.recomp = {
    enable = mkBoolOpt false;
  };

  config = mkIf cfg.enable {
    user.packages = [ pkg ];
    modules.games.steam.dirs = [ "${config.home.dataDir}/com.recomplauncher.app" ];
    modules.games.sunshine.apps.RecompLauncher = {
      cmd = "${pkg}/bin/recomplauncher";
      appId = "recomplauncher";
      # Its own Steam poster, which is a JPEG, which Sunshine won't take.
      image = pkgs.runCommand "recomplauncher-cover.png" { nativeBuildInputs = [ pkgs.imagemagick ]; } ''
        magick ${pkgs.recomplauncher-unwrapped.src}/src-tauri/steam-art/poster.jpg -depth 8 $out
      '';
    };
  };
}
