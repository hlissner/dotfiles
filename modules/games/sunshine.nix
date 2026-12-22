# modules/games/sunshine.nix --- for streaming to handhelds/the steam machine
#
# Steam Remote Play is slow and stuttery at larger resolutions due to Wayland
# forcing encoding on the CPU. Sunshine encodes with NVENC and lets each
# Moonlight client ask for its own resolution, framerate and bitrate. Also,
# headless sessions can operate indepedently of the user sitting at the PC
# (through a fake output, its own audio sink, and trapped input).

{ self, lib, config, options, pkgs, ... }:

with lib;
with self.lib;
let cfg = config.modules.games.sunshine;
    wm = config.modules.wm;
    nvidia = any (hasPrefix "gpu/nvidia") config.modules.profiles.hardware;
    niri = getExe config.programs.niri.package;
    coreutils = bin: getExe' pkgs.coreutils bin;

    firewall = port: {
      allowedTCPPorts = map (o: port + o) [ (-5) 0 21 ];
      allowedUDPPorts = map (o: port + o) [ 9 10 11 13 21 ];
    };

    hl = cfg.headless;
    sway = if hl.input then pkgs.sway-noop-seat else pkgs.sway;
    hlEnv = "sunshine-headless.env";
    hlTag = "sunshine.headless";
    hlPhys = "sunshine-headless";
    hlSeat = "seat1";
    hlSway = pkgs.writeText "sunshine-headless-sway.conf" ''
      output HEADLESS-1 mode 1920x1080@60Hz
      default_border none
      default_floating_border none
      # One screen, nobody to arrange it: the newest window gets all of it.
      for_window [tiling] fullscreen enable
      xwayland enable
      exec ${pkgs.writeShellScript "sunshine-headless-ready" ''
        printf '%s=%s\n' WAYLAND_DISPLAY "$WAYLAND_DISPLAY" DISPLAY "$DISPLAY" SWAYSOCK "$SWAYSOCK" \
          > "$XDG_RUNTIME_DIR/${hlEnv}"
        exec ${getExe' pkgs.systemd "systemd-notify"} --ready
      ''}
    '';

    # These launchers are single-instance; if they're already open, Sunshine
    # bails immediately on connection, so kill + restart them.
    evict = name: app: pkgs.writeShellScript "sunshine-${strings.sanitizeDerivationName name}" ''
      for pid in $(${niri} msg --json windows 2>/dev/null | ${getExe pkgs.jq} -r --arg re ${escapeShellArg app.appId} \
                     '[.[] | select(.pid != null and ((.app_id // "") | test($re; "i"))) | .pid] | unique | .[]'); do
        kill "$pid" 2>/dev/null &&
          ${coreutils "timeout"} 15 ${coreutils "tail"} --pid="$pid" -f /dev/null
      done
      exec ${app.cmd}
    '';
in {
  options.modules.games.sunshine = with types; {
    enable = mkBoolOpt false;
    output = mkOpt' (nullOr str) wm.primaryMonitor
      "The connector to stream (Sunshine's output_name). null lets it guess.";
    apps = mkOpt' (attrsOf (submodule {
      options.cmd = mkOpt' str null "The session lasts as long as this does.";
      options.appId = mkOpt' (nullOr str) null ''
        Regex (case-insensitive) for its window's app-id. With one, a copy
        that's open at the desk is closed first (niri only).
      '';
      options.image = mkOpt' (nullOr (either path str)) null ''
        Its cover in Moonlight: a PNG (Sunshine takes nothing else, and goes
        by the extension), 600x900 or thereabouts. null is Sunshine's blank.
      '';
    })) {} "The headless one's app list, for launchers to add themselves to.";
    headless = {
      enable = mkBoolOpt false;
      # Off, it's gamepads only, and stock sway.
      input = mkBoolOpt false;
      sink = mkOpt' str "sunshine-headless" "The sink its apps play into, and all it streams.";
      settings = mkOpt' (attrsOf (oneOf [ str int ])) {} ''
        Its sunshine.conf. `port` is what Moonlight needs to be told
        (HOST:PORT), and what the firewall is opened around.
      '';
      applications = mkOpt' (listOf attrs) [] "Its apps.json, `apps` rendered and anything else.";
    };
  };

  config = mkIf cfg.enable (mkMerge [{
    # nixpkgs' sunshine module still speaks pre-RFC42 services.avahi.publish.*,
    # so avahi warns on every eval. Same workaround as the printer profile.
    services.avahi = {
      publish = { enable = mkForce null; userServices = mkForce null; };
      settings.publish = {
        disable-publishing = false;
        disable-user-service-publishing = false;
        publish-addresses = true;
      };
    };

    # Sunshine's app launcher would spawn multiple instances of sunshine;
    # replace it with one that activates the existing service instead.
    environment.systemPackages = [
      (hiPrio (pkgs.makeDesktopItem {
        name = "dev.lizardbyte.app.Sunshine";
        desktopName = "Sunshine";
        icon = "dev.lizardbyte.app.Sunshine";
        exec = "systemctl --user start sunshine";
        actions.stop = { name = "Stop"; exec = "systemctl --user stop sunshine"; };
      }))
    ];

    services.sunshine = {
      enable = true;
      package = mkIf nvidia (pkgs.sunshine.override { cudaSupport = true; });
      openFirewall = false;  # see `firewall`
      autoStart = false;  # I'll management it myself
      capSysAdmin = true;

      settings = {
        sunshine_name = config.networking.hostName;
        capture = "kms";
        origin_web_ui_allowed = "pc";  # localhost
        output_name = mkIf (cfg.output != null) cfg.output;
        # The handhelds stream over wifi at 20-40 Mbps; AQ spends those bits
        # where the eye looks. Costs the encoder next to nothing.
        nvenc_spatial_aq = mkIf nvidia "enabled";
      };

      # Sunshine's own, found by name in its assets.
      applications.apps = [{ name = "Desktop"; image-path = "desktop.png"; }];
    };

    networking.firewall = firewall config.services.sunshine.settings.port;
  }

  (mkIf hl.enable {
    modules.games.sunshine.headless.applications =
      optional config.modules.games.steam.enable (
        let steam = "${config.programs.steam.package}/bin/steam";
            pgrep = "${getExe' pkgs.procps "pgrep"} -u \"$UID\" -x steam >/dev/null";
        in {
          name = "Steam";
          image-path = "steam.png";
          # There can only be one steam at a time
          cmd = "${pkgs.writeShellScript "sunshine-headless-steam" ''
            if ${pgrep}; then
              ${steam} -shutdown
              for _ in $(${coreutils "seq"} 120); do
                ${pgrep} || break
                ${coreutils "sleep"} 0.5
              done
            fi
            exec ${steam} -gamepadui
          ''}";
          # Careful: `steam -shutdown` with no Steam to shut down starts one.
          prep-cmd = [{ undo = "${pkgs.writeShellScript "sunshine-headless-steam-quit" ''
            ${pgrep} && ${steam} -shutdown
            exit 0
          ''}"; }];
        })
      ++ mapAttrsToList (name: app: {
        inherit name;
        cmd = if app.appId != null && wm.desktop == "niri" then "${evict name app}" else app.cmd;
      } // optionalAttrs (app.image != null) { image-path = "${app.image}"; }) cfg.apps;

    modules.games.sunshine.headless.settings =
      let state = "${config.home.stateDir}/sunshine-headless";
      in {
        sunshine_name = "${config.networking.hostName}-headless";
        port = mkDefault 48989;
        capture = "wlr";
        origin_web_ui_allowed = "pc";
        audio_sink = hl.sink;
        # Or it shares the other one's identity and Moonlight sees one host.
        file_state = "${state}/state.json";
        credentials_file = "${state}/state.json";
        pkey = "${state}/key.pem";
        cert = "${state}/cert.pem";
        log_path = "${state}/sunshine.log";
        file_apps = "${pkgs.writeText "sunshine-headless-apps.json"
          (toJSON { env = {}; apps = hl.applications; })}";
        # No EDID to answer to in here, so the client gets what it asked for.
        global_prep_cmd = toJSON [{
          do = "${pkgs.writeShellScript "sunshine-headless-fit" ''
            [ -z "''${SUNSHINE_CLIENT_WIDTH-}" ] || ${getExe' sway "swaymsg"} -- output HEADLESS-1 mode --custom \
              "''${SUNSHINE_CLIENT_WIDTH}x''${SUNSHINE_CLIENT_HEIGHT}@''${SUNSHINE_CLIENT_FPS:-60}Hz"
            exit 0
          ''}";
        }];
      } // optionalAttrs nvidia { nvenc_spatial_aq = "enabled"; }
        # They're uinput devices, and without a seat of their own niri is the
        # one listening for those.
        // optionalAttrs (!hl.input) { keyboard = "disabled"; mouse = "disabled"; };

    # HACK: Its keyboard, mouse and touchscreen (the patched Sunshine stamps
    #   them; see the overlay) go to a new seat, which is all it takes for niri
    #   to not see them.
    services.udev.extraRules = mkIf hl.input ''
      SUBSYSTEM=="input", ATTRS{phys}=="${hlPhys}", ENV{ID_INPUT_JOYSTICK}!="1", ENV{ID_SEAT}="${hlSeat}", OWNER="${config.user.name}", MODE="0600"
    '';

    networking.firewall = firewall hl.settings.port;

    services.pipewire.extraConfig = {
      pipewire."50-sunshine-headless"."context.objects" = [{
        factory = "adapter";
        args = {
          "factory.name" = "support.null-audio-sink";
          "node.name" = hl.sink;
          "node.description" = "Sunshine (headless)";
          "media.class" = "Audio/Sink";
          "audio.position" = "FL,FR";
        };
      }];
      pipewire-pulse."50-sunshine-headless"."stream.rules" = [{
        matches = [{ ${hlTag} = "1"; }];
        actions.update-props."target.object" = hl.sink;
      }];
    };

    environment.systemPackages = [
      (pkgs.makeDesktopItem {
        name = "sunshine-headless";
        desktopName = "Sunshine (headless)";
        icon = "dev.lizardbyte.app.Sunshine";
        exec = "systemctl --user start sunshine-headless";
        actions.stop = { name = "Stop"; exec = "systemctl --user stop sunshine-headless"; };
      })
    ];

    systemd.user.services.sunshine-headless-sway = {
      description = "A screen for Moonlight that isn't one of mine";
      partOf = [ "graphical-session.target" ];
      unitConfig.StopWhenUnneeded = true;
      # sway runs `exec` lines through `sh`, which a unit's PATH doesn't have.
      path = [ pkgs.xwayland pkgs.bash ];
      environment = {
        WLR_BACKENDS = "headless";
        WLR_LIBINPUT_NO_DEVICES = "1";
      } // optionalAttrs hl.input {
        WLR_BACKENDS = "headless,libinput";
        # A user unit is in nobody's logind session, so nobody will open a
        # device for it. It opens its own, and can for the ones udev gave me.
        LIBSEAT_BACKEND = "noop";
        LIBSEAT_NOOP_SEAT = hlSeat;
      };
      serviceConfig = {
        Type = "notify";
        NotifyAccess = "all";
        # Or it opens as a window in niri instead.
        UnsetEnvironment = "WAYLAND_DISPLAY DISPLAY NIRI_SOCKET SWAYSOCK";
        ExecStart = "${getExe sway} ${optionalString nvidia "--unsupported-gpu"} -c ${hlSway}";
        ExecStopPost = "${coreutils "rm"} -f %t/${hlEnv}";
      };
    };

    systemd.user.services.sunshine-headless = {
      description = "Sunshine, streaming a screen of its own";
      partOf = [ "graphical-session.target" ];
      requires = [ "sunshine-headless-sway.service" ];
      after = [ "sunshine-headless-sway.service" ];
      startLimitIntervalSec = 500;
      startLimitBurst = 5;
      environment = {
        PATH = mkForce null;  # as nixpkgs does for the other one
        LIBVIRTUALHID_PHYS = hlPhys;
        # Everything it starts inherits these two, Steam's jail included,
        # and they beat a sink asked for by name. They have to: FMOD, for
        # one, looks up which sink is the default and opens that. Pulse
        # clients are tagged, for pipewire-pulse to route by; PipeWire's own
        # take the target as given.
        PULSE_PROP = "${hlTag}=1";
        PIPEWIRE_PROPS = "{ target.object = ${hl.sink} }";
      };
      serviceConfig = {
        EnvironmentFile = "%t/${hlEnv}";
        ExecStartPre = "${coreutils "mkdir"} -p ${dirOf hl.settings.file_state}";
        # The bare binary: cap_sys_admin is for reading KMS, and this doesn't.
        ExecStart = "${getExe config.services.sunshine.package} ${
          (pkgs.formats.keyValue {}).generate "sunshine-headless.conf" hl.settings}";
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };
  })]);
}
