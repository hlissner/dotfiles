# modules/apps/browsers/librewolf/extensions/open-in-alt --- one profile to the other
#
# "Open Link in Alt Profile" on the default profile's link menu (shift-click
# for a new window). A WebExtension can't exec, so it's two halves: the
# extension beside this file adds the item and messages a native host, and the
# host does the launching.

{ lib, config, pkgs, ... }:

with lib;
let cfg = config.modules.apps.browsers.librewolf;
    profile = "librewolf/librewolf/${cfg.profileName}.default";
    id   = (importJSON ./manifest.json).browser_specific_settings.gecko.id;
    name = "open_in_alt";  # HOST in background.js
    host = pkgs.writeShellScript name ''
      PATH=${makeBinPath (with pkgs; [ coreutils jq util-linux ])}:$PATH
      # The wire format is a uint32 length, then that much JSON, each way.
      len=$(( $(head -c4 | od -An -tu4) ))
      head -c "$len" \
        | jq -r '.url, if .window then "--new-window" else "--new-tab" end' \
        | { read -r url; read -r flag
            # The host is SIGTERM'd, children and all, once LibreWolf has
            # its reply. setsid gets the new browser out from under that.
            setsid -f librewolf -P alt "$flag" "$url" </dev/null &>/dev/null; }
      printf '\2\0\0\0{}'
    '';
in {
  config = mkIf cfg.enable {
    # A symlink named after the ID is a "pointer file": LibreWolf loads the
    # directory behind it unpacked, so edits there land on the next launch.
    # This file comes along for the ride; LibreWolf doesn't care.
    home.configLink."${profile}/extensions/${id}" =
      "${config.hey.modulesDir}/apps/browsers/librewolf/extensions/open-in-alt";

    # It's unsigned and dropped in from outside, and LibreWolf answers either
    # by quietly disabling it. 14 is every scope but the profile's own. Without
    # the last, a new or changed extension is only noticed after startup, and
    # so only loaded on the launch after that.
    home.configFile."${profile}/user.js".text = ''
      user_pref("xpinstall.signatures.required", false);
      user_pref("extensions.autoDisableScopes", 14);
      user_pref("extensions.startupScanScopes", 1);
    '';

    programs.firefox.nativeMessagingHosts.packages = [
      (pkgs.writeTextDir "lib/mozilla/native-messaging-hosts/${name}.json"
        (builtins.toJSON {
          inherit name;
          description = "Opens a link in the alt Librewolf profile";
          path = "${host}";
          type = "stdio";
          allowed_extensions = [ id ];
        }))
    ];
  };
}
