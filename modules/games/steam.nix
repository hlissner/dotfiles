# modules/games/steam.nix

{ self, lib, config, options, pkgs, ... }:

with lib;
with self.lib;
let cfg = config.modules.games.steam;
    home = config.home;

    # Where a game's idea of ~/.config, ~/.local and ~/.cache ends up instead
    # of mine.
    jailDir = "${home.fakeDir}/.steam";

    # A dir under another listed dir is already in. Saves the bwrap line from
    # naming every roms/SYS on the NAS.
    dirs = filter (d: d != "" && !any (p: p != d && hasPrefix "${p}/" d) cfg.dirs)
                  (unique cfg.dirs);

    # Everything else on the session bus is a way out; systemd's `StartUnit`
    # alone would make the rest of this pointless.
    busNames = [
      "com.feralinteractive.GameMode"
      "org.freedesktop.Notifications"
      "org.freedesktop.ScreenSaver"
      "org.freedesktop.portal.Desktop"
      "org.kde.StatusNotifierWatcher"
    ];

    # Proton is a compatibility layer, not a sandbox: Z: is / and a Windows
    # binary can make Linux syscalls. So Steam's own bwrap (which binds every
    # top-level dir straight through) gets my home, /media, the runtime dir and
    # the session bus taken back out of it, bar what's listed. This won't stop
    # anything from stealing my Steam session or poking around the LAN.
    jail = ''
      rt=$XDG_RUNTIME_DIR
      mkdir -p ${jailDir}/{config,local,cache} ${home.cacheDir}/nvidia
      # bwrap is told to stay in $PWD, which likely no longer exists in there.
      cd ${home.fakeDir}

      # The proxy lives for as long as something holds the other end of this
      # pipe, i.e. until the last process in the sandbox is gone.
      exec {bus}< <(
        ${pkgs.xdg-dbus-proxy}/bin/xdg-dbus-proxy --fd=3 3>&1 >&2 \
          "''${DBUS_SESSION_BUS_ADDRESS:-unix:path=$rt/bus}" "$rt/steam-bus.$$" --filter \
          --own='com.steampowered.*' ${concatMapStringsSep " " (n: "--talk=${n}") busNames}
        rm -f "$rt/steam-bus.$$")
      read -rN1 -u $bus

      jail=(
        # Or /proc/PID/root of anything else of mine is a door back out. gamemode
        # registers by pidfd, so it doesn't mind.
        --unshare-pid
        --sync-fd $bus
        --tmpfs /home
        --tmpfs /media
        # My fake home's .config and .local are links to the real ones, so
        # these catch the games that ignore XDG as well as the ones that don't.
        --bind ${jailDir}/config ${home.configDir}
        --bind ${jailDir}/local ${dirOf home.dataDir}
        # Mine has browser profiles in it, and p10k dumps my shell sources.
        --bind ${jailDir}/cache ${home.cacheDir}
        ${concatMapStringsSep "\n    " (d: "--bind-try ${escapeShellArg d} ${escapeShellArg d}") dirs}
        --perms 0700 --tmpfs "$rt"
        --bind "$rt/steam-bus.$$" "$rt/bus"
        --setenv DBUS_SESSION_BUS_ADDRESS "unix:path=$rt/bus"
        ${optionalString noSystemBus "--tmpfs /run/dbus"}
      )
      for s in $WAYLAND_DISPLAY pipewire-0 pulse; do
        jail+=(--ro-bind-try "$rt/$s" "$rt/$s")
      done
      [[ -d /run/agenix.d ]] && jail+=(--tmpfs /run/agenix.d)
    '';

    noSystemBus = !config.networking.networkmanager.enable;
in {
  options.modules.games.steam = with types; {
    enable = mkBoolOpt false;
    libraryDir = mkOpt str "${config.home.dataDir}/Steam";
    # All that Steam, and whatever it launches, gets to see of $HOME and
    # /media. Read-write; what doesn't exist at launch is skipped.
    dirs = mkOpt (listOf str) [];
  };

  config = mkIf cfg.enable {
    modules.games.steam.dirs = [
      home.fakeDir
      "${home.dataDir}/Steam"
      cfg.libraryDir
    ] ++ map (n: "${home.cacheDir}/${n}") [
      # Or every game compiles its shaders all over again.
      "mesa_shader_cache" "mesa_shader_cache_db" "nvidia" "nv"
    ];

    # Moves Windows thread-sync primitives into the kernel, cutting wineserver
    # overhead, improving 1% lows in CPU-heavy games/apps. Needs kernel 6.14+
    # and a Proton that uses it: GE-Proton enables it automatically when the
    # module is present; upstream Proton may still want PROTON_USE_NTSYNC=1 in
    # the game's launch options depending on version.
    boot.kernelModules = [ "ntsync" ];

    programs = {
      steam = {
        enable = true;
        package = mkIf config.modules.xdg.enable (pkgs.steam.override {
          # Obey XDG, damn it!
          extraProfile = ''export HOME="''${XDG_FAKE_HOME:-$HOME}"'';
          # Fix steam remote streaming on Wayland.
          extraArgs =
            if any (hasPrefix "gpu/nvidia") config.modules.profiles.hardware
            then "-pipewire-dmabuf"  # works better on nvidia gpus (YMMV)
            else "-pipewire";
          # HACK: Without NetworkManager (I use networkd), Steam waits for the
          #   network an extra 10-20s during login. By disabling the system bus,
          #   it'll skip that, buying us a *much* faster steam startup time.
          extraEnv = {
            # Mine is in /tmp, which Steam's bwrap empties on every launch.
            __GL_SHADER_DISK_CACHE_PATH = "${home.cacheDir}/nvidia";
          } // optionalAttrs noSystemBus {
            DBUS_SYSTEM_BUS_ADDRESS = "unix:abstract=steam-no-system-bus";
          };
          extraPreBwrapCmds = jail;
          extraBwrapArgs = [ ''"''${jail[@]}"'' ];
        });
        remotePlay.openFirewall = true;
        # gamescopeSession.enable = true;
        extraPackages = with pkgs; [ gamescope mangohud ];
        extraCompatPackages = with pkgs; [ proton-ge-bin ];
      };

      # Makes gamemoderun available, but it must be selectively enabled for
      # games by changing said game's launch options to 'gamemoderun %command%'.
      gamemode = {
        enable = true;
        settings = {
          general = {
            inhibit_screensaver = 0;
            renice = 10;
          };
          # nixpkgs gives gamemoded a PATH of pkexec and nothing else, so a
          # hook's `env zsh` never resolved. Borrow the user manager's.
          custom =
            let hook = state: "${pkgs.systemd}/bin/systemd-run --user --collect --quiet ${config.hey.bin} hook on-gamemode ${state}";
            in { start = hook "on"; end = hook "off"; };
        };
      };

      # E.g. 'gamemoderun gamescope -f -W 2560 -H 1440 -r 144 -- %command%'
      # Helpful options:
      #   --adaptive-sync
      #   --force-grab-cursor
      #   --mangoapp
      #   --expose-wayland
      gamescope = {
        enable = true;
        capSysNice = false;
      };
    };

    user.packages = with pkgs; [
      steam-rom-manager
    ];

    user.extraGroups = [ "gamemode" ];

    # Ensure Steam opens in the workspace that it was launched from. Because of
    # the 5-10s startup time, I can't go anywhere else or Steam will follow me.
    home.dataFile."applications/steam.desktop" = mkIf (config.modules.wm.desktop == "niri") {
      source = let
        launch = pkgs.writeShellScript "steam-launch" ''
          ${config.hey.bin} wm launch -a '^(steam|gamescope|steam_app_(default|[0-9]+))$' -- steam "$@"
          # A second `steam` only pokes the running one and comes straight back;
          # the controller stays on until the real one is gone.
          ${pkgs.procps}/bin/pgrep -u "$UID" -x steam >/dev/null || ${config.hey.bin} .dev steam-controller off
        '';
      in pkgs.runCommand "steam.desktop" {} ''
        sed 's@^Exec=steam@Exec=${launch}@' \
          ${config.programs.steam.package}/share/applications/steam.desktop > $out
      '';
    };

    # Better for steam proton games
    systemd.user.settings.Manager.DefaultLimitNOFILE = mkDefault 1048576;
  };
}
