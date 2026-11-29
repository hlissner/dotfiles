{ self, lib, config, options, pkgs, ... }:

with lib;
with self.lib;
let cfg = config.modules.shell.gnupg;
in {
  options.modules.shell.gnupg = with types; {
    enable   = mkBoolOpt false;
    cacheTTL = mkOpt int 3600;  # 1hr
  };

  config = mkIf cfg.enable {
    environment.sessionVariables.GNUPGHOME = "$HOME/.config/gnupg";

    # systemd.user.services.gpg-agent.serviceConfig.Environment = [
    #   "GNUPGHOME=${config.home.configDir}/gnupg"
    # ];

    programs.gnupg = {
      agent = {
        enable = true;
        pinentryPackage =
          let pinentry = pkgs.pinentry-rofi.override { rofi = pkgs.rofi-unwrapped; };
              exe = pinentry.meta.mainProgram;
          in mkWrapper pinentry ''
            wrapProgram "$out/bin/${exe}" \
              --set-default ROFI_PLACEHOLDER '"Enter passphrase..."' \
              --run '${config.hey.bin} wm play-sound notify-critical >/dev/null 2>&1 &'
          '' // { meta.mainProgram = exe; };
      };
    };

    home.configFile."gnupg/gpg-agent.conf".text = ''
      default-cache-ttl ${toString cfg.cacheTTL}
      allow-emacs-pinentry
      allow-loopback-pinentry
    '';
  };
}
