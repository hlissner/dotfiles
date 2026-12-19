# modules/games/gamemode.nix

{ self, lib, config, options, pkgs, ... }:

with lib;
with self.lib;
let cfg = config.modules.games.gamemode;
in {
  options.modules.games.gamemode = {
    enable = mkBoolOpt false;
  };

  config = mkIf cfg.enable {
    programs.gamemode = {
      enable = true;
      settings = {
        general = {
          inhibit_screensaver = 0;
          renice = 10;
        };
        # These don't run in a typical shell env without systemd-run
        custom =
          let hook = state: "${pkgs.systemd}/bin/systemd-run --user --collect --quiet ${config.hey.bin} hook on-gamemode ${state}";
          in { start = hook "on"; end = hook "off"; };
      };
    };

    user.extraGroups = [ "gamemode" ];
  };
}
