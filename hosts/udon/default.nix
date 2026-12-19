# Udon -- my primary powerhouse

{ self, lib, ... }:

with lib;
with builtins;
{
  system = "x86_64-linux";

  modules = {
    xdg.ssh.enable = true;

    profiles = {
      role = "workstation";
      user = "hlissner";
      networks = [ "ca" ];
      hardware = [
        "cpu/amd"
        "gpu/nvidia"
        "audio"
        "audio/realtime"
        "ssd"
        "ergodox"
        "bluetooth"
      ];
    };

    wm = {
      desktop = "niri";
      plymouth = {
        enable = true;
        seamless = true;
      };
      niri = {
        monitors = [
          { output = "HDMI-A-2";
            mode = "2560x1440@120.000";
            position = { x = 1920; y = 2160; };
            vrr = "on-demand";
            primary = true; }
          { output = "DP-2";
            position = { x = 0; y = 2191; }; }
          { output = "DP-3";
            position = { x = 4480; y = 2191; }; }
          # For later, when I switch on the tv
          { output = "HDMI-A-1";
            mode = "3840x2160@120.000";
            position = { x = 1280; y = 0; };
            vrr = "on-demand";
            layout = "gaps 4";
            off = true; }
        ];
      };
    };

    ai.claude.enable = true;

    apps = {
      term.default = "foot";
      term.foot.enable = true;

      ## Extra
      flatpak = {
        enable = true;
        ensure = [
          "com.bambulab.BambuStudio"
          "us.zoom.Zoom"
          "org.signal.Signal"
        ];
      };
      rofi.enable = true;
      libreoffice.enable = true;
      godot.enable = true;
      # feishin.enable = true;
      supersonic.enable = true;

      browsers.default = "librewolf";
      browsers.librewolf.enable = true;
      browsers.chrome.enable = true;
      media.cad.enable = true;
      media.daw.enable = true;
      media.graphics.enable = true;
      media.music.enable = true;
      media.video.enable = true;
      # media.video.capture.enable = true;
      # media.pdf.enable = true;
    };
    games = {
      steam = {
        enable = true;
        libraryDir = "/media/data/SteamLibrary";
        # ~/games, and the NAS half of what it links to.
        dirs = [
          "/media/data/games"
          "/media/nas/media/games"
        ];
      };
      doom = {
        enable = true;
        wadsDir = "/media/nas/media/games/doom";
      };
      sunshine = {
        enable = true;
        clients = {
          machine = {};
          deck.mode = "1920x1080@60.000";
          rp6.mode  = "1920x1080@120.000";
          rpd.mode  = "1920x1080@120.000";
          o3p.mode  = "1920x1080@120.000";
        };
      };
      recomp.enable = true;
      emulators =
        let nas = "/media/nas/media/games";
        in {
          enable = true;
          rommix.enable = true;
          romsDir = "${nas}/roms";
          biosDir = "${nas}/bios-retroarch";
          systems = {
            arcade = {}; dos = {}; nes = {}; snes = {}; genesis = {}; gba = {};
            nds = {}; n64 = {}; saturn = {}; psx = {}; psp = {}; ps2 = {}; ps3 = {};
            wii = {}; psvita = {}; switch = {}; switch2 = {}; xbox = {};
            # Romm's slugs, not ES-DE's
            neogeo.path       = "${nas}/roms/neogeomvs";
            dreamcast.path    = "${nas}/roms/dc";
            gc.path           = "${nas}/roms/ngc";
            n3ds.path         = "${nas}/roms/3ds";
            pico8.path        = "${nas}/roms/pico";
          };
        };
    };
    dev = {
      cc.enable = true;
      lua.enable = true;
    };
    editors = {
      default = "nvim";
      emacs.enable = true;
      vim.enable = true;
    };
    shell = {
      direnv.enable = true;
      git.enable = true;
      gnupg.enable = true;
      tmux.enable = true;
      vaultwarden.enable = true;
      yazi.enable = true;
      zsh.enable = true;
    };
    services = {
      ssh.enable = true;
    };
    system = {
      utils.enable = true;
    };
    virt = {
      qemu.enable = true;
      wine.enable = true;
    };
  };

  ## local config
  config = { pkgs, config, ... }: {
    modules.games.steam.dirs = [ "${config.home.dir}/games" ];

    # For hosts/pi, which has 1GB and no business compiling anything.
    boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

    programs.kdeconnect = {
      enable = true;
      package = pkgs.kdePackages.kdeconnect-kde;
    };

    home.dataLink =
      let games = config.modules.games.emulators;
          media = [ "covers" "backcovers" "screenshots" ];
      in optionalAttrs games.enable (
           genAttrs' [ "prod.keys" "title.keys" ] (f:
             nameValuePair "eden/keys/${f}" "${games.systems.switch.bios}/${f}"))
         // optionalAttrs (games.enable && games.es-de.enable) (
           listToAttrs (concatMap
                (sys: map (m: nameValuePair "es-de/downloaded_media/${sys}/${m}"
                                            "${games.systems.${sys}.path}/${m}")
                          media)
                (attrNames games.systems)));

    user.packages = with pkgs; [
      guitarix
      gxplugins-lv2
      ladspaPlugins
    ];
  };

  hardware = { config, pkgs, ... }: {
    # Disable all USB wakeup events to ensure restful sleep. This system has
    # many peripherals attached to it (shared between Windows and Linux) that
    # can unpredictably wake it otherwise. Ensures *only* the power button can
    # wake it up.
    systemd.services.hey-fix-suspend = {
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        for ev in $(grep enabled /proc/acpi/wakeup | cut --fields=1); do
           echo $ev > /proc/acpi/wakeup || true
        done
      '';
      wantedBy = [ "multi-user.target" ];
    };

    # My realtek BT dongle wakes from system sleep and finds my BT devices (like
    # my apple trackpad), formerly connected before the system went to sleep,
    # "gone", so the dongle goes back to sleep. The trackpad responds to the
    # dongle's ACK but finds it asleep, so it goes back to sleep. The dongle
    # reacts to *that* response but find it asleep... Rinse and repeat. This
    # alone wasn't enough; the bluetooth profile's on-suspend hook does the rest.
    hey.hooks =
      let bctl = getExe' config.hardware.bluetooth.package "bluetoothctl";
          dir = "$XDG_RUNTIME_DIR/hey";
          marker = "${dir}/bt-powered";
      in {
        "on-suspend".bluetooth = ''
          rm -f ${marker}
          if ${bctl} show | grep -q 'Powered: yes'; then
            mkdir -p ${dir} && touch ${marker}
            ${bctl} power off >/dev/null
          fi
        '';
        "on-wakeup".bluetooth = ''
          [[ -f ${marker} ]] && ${bctl} power on >/dev/null
        '';
      };

    # ...But sometimes the monitors will fall asleep and I'll forget I haven't
    # suspended the system so I'll press the power button thinking I'm waking it
    # up, only to initiate shutdown, so no-op the power button.
    services.logind.settings.Login.HandlePowerKey = "ignore";

    # For the Steam controller
    hardware.steam-hardware.enable = true;
    # For 8BitDo SN30 Pro controller
    services.udev.packages = [ self.packages.udev-hid-bpf ];
    # The usual fix for gamepads that pair over bluetooth and then drop or never
    # connect, like the 8Bitdo SN30 Pro.
    boot.extraModprobeConfig = "options bluetooth disable_ertm=1";

    fileSystems = {
      "/" = {
        device = "/dev/disk/by-label/nixos";
        fsType = "ext4";
        options = [ "noatime" "errors=remount-ro" ];
      };
      "/boot" = {
        device = "/dev/disk/by-label/BOOT";
        fsType = "vfat";
      };
      "/home" = {
        device = "/dev/disk/by-label/home";
        fsType = "ext4";
        options = [ "noatime" ];
      };

      "/media/data" = {
        device = "/dev/disk/by-label/data";
        fsType = "ext4";
        options = [ "noatime" "noauto" "nofail" "x-systemd.automount" ];
      };
      "/media/data1" = {
        device = "/dev/disk/by-label/data1";
        fsType = "ext4";
        options = [ "noatime" "noauto" "nofail" "x-systemd.automount" ];
      };
      "/media/backup" = {
        device = "/dev/disk/by-label/backup";
        fsType = "ext4";
        options = [ "noatime" "noauto" "nofail" "x-systemd.automount" ];
      };

      "/media/nas" = {
        device = "nas0.lan:/mnt/nas/users/hlissner/files";
        fsType = "nfs";
        options = [ "noauto" "nofail" "noatime" "nfsvers=4.2" "x-systemd.automount" "x-systemd.idle-timeout=600" ];
      };
      "/media/dl" = {
        device = "nas0.lan:/mnt/nas/media";
        fsType = "nfs";
        options = [ "noauto" "nofail" "noatime" "nfsvers=4.2" "x-systemd.automount" "x-systemd.idle-timeout=600" ];
      };
    };
    swapDevices = [];
  };
}
