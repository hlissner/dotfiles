# modules/games/emulators/es-de.nix
#
# A frontend for what's already on disk (i.e. the NAS). It knows nothing but
# what the two XML files here tell it: which systems exist, where their roms
# are, and what to run them with. ./default.nix installs the things they name.

{ self, lib, config, pkgs, ... }:

with lib;
with self.lib;
let emu = config.modules.games.emulators;
    cfg = emu.es-de;
    table = import ./_systems.nix;

    soOf = c: "${replaceStrings ["-"] ["_"] pkgs.libretro.${c}.core}_libretro.so";
    commandOf = s:
      if s.command != null then s.command
      else "%EMULATOR_RETROARCH% -f -L %CORE_RETROARCH%/${soOf s.core} %ROM%";

    systemXml = name: s: ''
      <system>
        <name>${name}</name>
        <fullname>${escapeXML table.${name}.fullname}</fullname>
        <path>${escapeXML s.path}</path>
        <extension>${table.${name}.extensions}</extension>
        <command>${escapeXML (commandOf s)}</command>
        <platform>${table.${name}.alias or name}</platform>
        <theme>${table.${name}.alias or name}</theme>
      </system>
    '';

    # ES-DE is an XWayland window, so it gets steam input, but emulators open in
    # native Wayland windows, so Steam doesn't propagate steam input
    # (controllers) to them.
    esde = mkWrapper self.packages.es-de ''
      wrapProgram $out/bin/es-de \
        --set ESDE_APPDATA_DIR "${cfg.dataDir}" \
        --run '[ -n "$SteamGameId" ] && unset WAYLAND_DISPLAY'
    '';
in {
  options.modules.games.emulators.es-de = with types; {
    enable = mkBoolOpt false;
    dataDir = mkOpt str "${config.home.dataDir}/es-de";
  };

  config = mkIf (emu.enable && cfg.enable) (mkMerge [
    {
      user.packages = [ esde ];
      modules.games.steam.dirs = [ cfg.dataDir ];

      home.file."${cfg.dataDir}/custom_systems/es_systems.xml".text = ''
        <?xml version="1.0"?>
        <systemList>
          <loadExclusive/>
        ${concatStrings (mapAttrsToList systemXml emu.systems)}</systemList>
      '';

      # These add to ES-DE's own rules, so only what it can't find by itself:
      # RetroArch's cores (in the store), and emulators it's never heard of.
      home.file."${cfg.dataDir}/custom_systems/es_find_rules.xml".text = ''
        <?xml version="1.0"?>
        <ruleList>
          <emulator name="LICHII">
            <rule type="systempath">
              <entry>lichii</entry>
            </rule>
          </emulator>
        ${optionalString emu.retroarch.enable ''
          <core name="RETROARCH">
            <rule type="corepath">
              <entry>${emu.retroarch.package}/lib/retroarch/cores</entry>
            </rule>
          </core>
        ''}</ruleList>
      '';
    }
  ]);
}
