# modules/games/emulators/default.nix
#
# I've got plenty on my retro backlog to keep me busy while modern AAA goes
# silly.

{ self, lib, config, options, pkgs, ... }:

with lib;
with self.lib;
let cfg = config.modules.games.emulators;
    table = import ./_systems.nix;

    # PICO-8 is paid and not in nixpkgs. Engine lives on my NAS instead (zipped,
    # because RomM's firmware dirs are flat), and needs patching to work in
    # nixos, so I unpack a local copy to patch on first invocation.
    pico8 =
      let libs = makeLibraryPath (with pkgs; [ SDL2 libGL ]);
          zip = "${cfg.systems.pico8.bios}/amd64.zip";
      in pkgs.writeShellScriptBin "pico8" ''
        dir=${config.home.cacheDir}/pico-8
        if [ ! "$dir/pico8_dyn" -nt "${zip}" ] || [ "$(cat "$dir/.libs" 2>/dev/null)" != "${libs}" ]; then
          mkdir -p "$dir"
          ${pkgs.unzip}/bin/unzip -ojq "${zip}" amd64/pico8_dyn amd64/pico8.dat -d "$dir"
          chmod u+w "$dir/pico8_dyn" "$dir/pico8.dat"
          ${pkgs.patchelf}/bin/patchelf \
            --set-interpreter ${pkgs.glibc}/lib/ld-linux-x86-64.so.2 \
            --set-rpath ${libs} "$dir/pico8_dyn"
          echo "${libs}" > "$dir/.libs"
        fi
        export PATH=${pkgs.wget}/bin:$PATH
        exec "$dir/pico8_dyn" -home ${config.home.dataDir}/lexaloffle "$@"
      '';

    # xemu has no flags for its BIOS, only a config it rewrites on exit, and
    # saves go *into* the HDD image and EEPROM. So those two get a local copy
    # and the config is seeded once; after that it's xemu's (and mine) to edit.
    xemu =
      let bios = cfg.systems.xbox.bios;
      in pkgs.writeShellScriptBin "xemu" ''
        dir=${config.home.dataDir}/xemu/xemu
        if [ ! -e "$dir/xemu.toml" ]; then
          mkdir -p "$dir"
          cp -n "${bios}/xbox_hdd.qcow2" "${bios}/xbox_eeprom.bin" "$dir/"
          chmod u+w "$dir/xbox_hdd.qcow2" "$dir/xbox_eeprom.bin"
          cat > "$dir/xemu.toml" <<EOF
        [sys.files]
        bootrom_path = '${bios}/mcpx_1.0.bin'
        flashrom_path = '${bios}/Complex_4627.bin'
        eeprom_path = '$dir/xbox_eeprom.bin'
        hdd_path = '$dir/xbox_hdd.qcow2'
        EOF
        fi
        exec ${pkgs.xemu}/bin/xemu "$@"
      '';

    # Vita3K only runs what's installed in its ux0, by title ID, and ES-DE's
    # answer is a .psvita stub per game. My dumps are NoNpDrm zips whose first
    # dir *is* the title ID, so read it from there: run it if it's installed,
    # otherwise hand over the zip, which installs it and then runs it.
    vita3k =
      let bios = cfg.systems.psvita.bios;
      in pkgs.writeShellScriptBin "vita3k" ''
        v3k=${pkgs.vita3k}/bin/vita3k
        pref=${config.home.dataDir}/Vita3K/Vita3K
        # The update check has no flag and no GUI toggle, only this key, in a
        # file Vita3K rewrites on every launch. Because of course it does.
        conf=${config.home.configDir}/Vita3K/config.yml
        [ -e "$conf" ] || { mkdir -p "''${conf%/*}"; echo --- > "$conf"; }
        sed -i -e '/^check-for-updates-mode:/d' -e '/^---$/a check-for-updates-mode: 0' "$conf"
        case "$1" in *.zip|*.ZIP)
          [ -d "$pref/vs0/vsh" ] || "$v3k" --firmware "${bios}/PSVUPDAT.PUP"
          [ -d "$pref/sa0/data/font" ] || "$v3k" --firmware "${bios}/PSP2UPDAT.PUP"
          id=$(${pkgs.unzip}/bin/unzip -Z1 "$1" | sed -n 's|^app/\([A-Z0-9]\{9\}\)/.*|\1|p' | head -n1)
          [ -n "$id" ] && [ -d "$pref/ux0/app/$id" ] && exec "$v3k" -r "$id"
          # Its CLI splits a path on spaces and takes a leading / for a
          # Windows-style flag, then drops it. Every path I have is both, so
          # it gets a relative alias.
          ln -sf "$1" "$pref/install.zip"
          cd "$pref" && exec "$v3k" install.zip
        esac
        exec "$v3k" "$@"
      '';

    # %EMULATOR_X% -> the package with that binary. The commands are in ES-DE's
    # syntax whether or not ES-DE is what runs them; here they only say which
    # standalones a system wants.
    emulators = {
      PCSX2 = pkgs.pcsx2;
      RPCS3 = pkgs.rpcs3;
      DOLPHIN = pkgs.dolphin-emu;
      EDEN = self.packages.eden-nightly;
      LICHII = self.packages.lichii;
      AZAHAR = pkgs.azahar;
      SHADPS4 = pkgs.shadps4;
      XENIA = pkgs.xenia-canary;
    } // optionalAttrs (cfg.systems ? pico8) { "PICO-8" = pico8; }
      // optionalAttrs (cfg.systems ? xbox) { XEMU = xemu; }
      // optionalAttrs (cfg.systems ? psvita) { VITA3K = vita3k; };

    emulatorsOf = cmd:
      map head (filter isList (split "%EMULATOR_([A-Z0-9-]+)%" cmd));

    cores = unique (map (s: s.core) (filter (s: s.command == null) (attrValues cfg.systems)));
    used = unique (filter (e: e != "RETROARCH")
      (concatMap (s: emulatorsOf s.command) (filter (s: s.command != null) (attrValues cfg.systems))));
    # Known ones only, so an unknown one is the assertion's to report.
    standalones = map (e: emulators.${e}) (filter (e: emulators ? ${e}) used);

    retroarch =
      let rCfg = cfg.retroarch;
          toCfg = v: if isBool v then boolToString v else toString v;
      in pkgs.wrapRetroArch {
        cores = map (c: pkgs.libretro.${c}) (unique rCfg.cores);
        settings = mapAttrs (_: toCfg) (
          {
            video_shader_dir = "${pkgs.libretro-shaders-slang}/share/libretro/shaders";
          }
          // optionalAttrs (cfg.biosDir != "") { system_directory = cfg.biosDir; }
          // optionalAttrs (cfg.romsDir != "") { rgui_browser_directory = cfg.romsDir; }
          // rCfg.settings
        );
      };
in {
  options.modules.games.emulators = with types; {
    enable = mkBoolOpt false;
    romsDir = mkOpt str "";
    biosDir = mkOpt str "";
    # From ES-DE's system names; an empty attrset takes the defaults
    systems = mkOpt (attrsOf (submodule ({ name, config, ... }: {
      options = {
        path = mkOpt str (
          if cfg.romsDir != "" then "${cfg.romsDir}/${name}"
          else throw "modules.games.emulators: set romsDir, or systems.${name}.path");
        # roms/SYS -> bios/SYS, so a system whose path is under RomM's slug
        # (ngc, not gc) finds its BIOS under that slug too.
        bios = mkOpt str "${dirOf (dirOf config.path)}/bios/${baseNameOf config.path}";
        # A raw ES-DE command or pkgs.libretro attribute
        core = mkOpt (nullOr str) (table.${name}.core or null);
        command = mkOpt (nullOr str) (table.${name}.command or null);
      };
    }))) {};
    retroarch = {
      enable = mkBoolOpt true;
      # Names from pkgs.libretro. Use `nix eval
      # .#inputs.nixpkgs.legacyPackages...  .libretro --apply
      # builtins.attrNames` to list them.
      cores = mkOpt (listOf str) [
        "beetle-psx-hw"
        "fbneo"
        "gambatte"
        "genesis-plus-gx"
        "mgba"
        "mupen64plus"
        "nestopia"
        "snes9x"
      ];
      settings = mkOpt (attrsOf (oneOf [ str bool int float ])) {};
      # Read-only in spirit: for a frontend that needs to know where the cores are.
      package = mkOpt package retroarch;
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      assertions = [
        { assertion = all (n: table ? ${n}) (attrNames cfg.systems);
          message = "modules.games.emulators.systems: unknown system(s): ${toString (filter (n: !(table ? ${n})) (attrNames cfg.systems))}"; }
        { assertion = all (e: emulators ? ${e}) used;
          message = "modules.games.emulators: no package for emulator(s): ${toString (filter (e: !(emulators ? ${e})) used)}"; }
      ];

      user.packages = standalones
        ++ optional (cfg.systems ? psvita) (mkLauncherEntry "Vita3K" {
          description = "PlayStation Vita emulator";
          icon = "${pkgs.vita3k}/share/icons/hicolor/scalable/apps/org.vita3k.vita3k.svg";
          exec = "${vita3k}/bin/vita3k";
          categories = [ "Game" "Emulator" ];
        });
      services.udev.packages = standalones;

      # The frontends get launched from Steam (for steam input), so everything
      # they start is in Steam's sandbox, where a dir I haven't vouched for is
      # an emulator that boots with no saves and no complaint.
      modules.games.steam.dirs =
        [ cfg.romsDir cfg.biosDir ]
        ++ concatMap (s: [ s.path s.bios ]) (attrValues cfg.systems)
        ++ concatMap (n: map (d: "${d}/${n}") (with config.home; [ configDir dataDir cacheDir ])) [
          "PCSX2" "rpcs3" "dolphin-emu" "eden" "lichii" "azahar-emu"
          "retroarch" "lexaloffle" "pico-8" "xemu" "Vita3K" "shadPS4" "Xenia"
        ];

      # Each standalones has its own opinions on where BIOSes live. Only link
      # plain read-only files; otherwise, it needs to be installed through a GUI
      # (rpcs3, eden, wii NAND, etc).
      home.configLink = optionalAttrs (cfg.systems ? ps2) {
        "PCSX2/bios" = cfg.systems.ps2.bios;
      };
      # Per file, not the dir: Dolphin writes SRAM and memcards next to them,
      # and Azahar wants nand/ and sdmc/ beside sysdata/.
      home.dataLink =
        let files = sys: dir: src: fs: optionalAttrs (cfg.systems ? ${sys}) (listToAttrs (map
              (f: nameValuePair "${dir}/${f}" "${src}/${f}") fs));
            bios = sys: cfg.systems.${sys}.bios;
        in files "gc" "dolphin-emu/GC" (bios "gc") [ "dsp_rom.bin" "dsp_coef.bin" ]
        # bios/ngc only has the IPLs zipped; the per-region dirs Dolphin wants
        # exist in the EmuDeck tree alone.
        // files "gc" "dolphin-emu/GC" "${cfg.biosDir}/dolphin-emu/Sys/GC" [ "USA/IPL.bin" "EUR/IPL.bin" "JAP/IPL.bin" ]
        // files "n3ds" "azahar-emu/sysdata" (bios "n3ds") [ "aes_keys.txt" "seeddb.bin" ];
    }

    (mkIf cfg.retroarch.enable {
      user.packages = [ cfg.retroarch.package ];
      modules.games.emulators.retroarch.cores = cores;
    })
  ]);
}
