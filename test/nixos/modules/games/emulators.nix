# test/nixos/modules/games/emulators.nix --- tests for modules/games/emulators/
#
# ES-DE launches whatever .so the XML names and RetroArch ships whatever `cores`
# built, and nothing between them checks that they agree: the first sign of a
# mismatch is a game that won't start. The suite pins the two to each other, and
# the expectation comes from pkgs.libretro, not a list here.

{ evalConfig, lib, pkgs, ... }:

with lib;
let
  systems = {
    nes = {}; psx = {}; ps2 = {}; gc = {}; nds = {};
    dreamcast.path = "/nas/roms/dc";
    n3ds.path = "/nas/roms/3ds";
    pico8.path = "/nas/roms/pico";
  };
  on = evalConfig [{ modules.games.emulators = {
    enable = true; es-de.enable = true; romsDir = "/nas/roms"; inherit systems;
  }; }];
  emu = on.modules.games.emulators;
  xmlOf = c: c.home.file."${c.modules.games.emulators.es-de.dataDir}/custom_systems/es_systems.xml".text;
  xml = xmlOf on;

  cores = map (s: s.core) (filter (s: s.command == null) (attrValues emu.systems));
  soOf = c: "${replaceStrings ["-"] ["_"] pkgs.libretro.${c}.core}_libretro.so";
in {
  testEveryCoreIsBuiltAndNamed = {
    expr = {
      notBuilt = subtractLists emu.retroarch.cores cores;
      notNamed = filter (c: !(hasInfix "%CORE_RETROARCH%/${soOf c} %ROM%" xml)) cores;
    };
    expected = { notBuilt = []; notNamed = []; };
  };

  # The NAS is {roms,bios}/SYS, and SYS is whatever the roms dir is called
  # (RomM's slug), not ES-DE's name for the system.
  testBiosMirrorsTheRomsDir = {
    expr = { inherit (emu.systems.nes) path bios; dc = emu.systems.dreamcast.bios; };
    expected = { path = "/nas/roms/nes"; bios = "/nas/bios/nes"; dc = "/nas/bios/dc"; };
  };

  # PICO-8 isn't a package but a wrapper over the NAS copy; ES-DE finds it as
  # `pico8` on PATH, so the name and the directory it points at both matter.
  # What flags it's launched with don't.
  testPico8WrapsTheFirmwareCopy = {
    expr =
      let wrapper = findFirst (p: p.name == "pico8") null on.user.packages;
      in {
        installed = wrapper != null;
        runsFromBios = wrapper != null && hasInfix emu.systems.pico8.bios wrapper.text;
        launched = hasInfix "%EMULATOR_PICO-8%" xml;
      };
    expected = { installed = true; runsFromBios = true; launched = true; };
  };

  # ES-DE will list an nsz for any Eden, but only the nightly can open one.
  testSwitchRunsCompressedDumps = {
    expr =
      let c = evalConfig [{ modules.games.emulators = {
            enable = true; es-de.enable = true; romsDir = "/nas/roms"; systems.switch = {};
          }; }];
      in {
        listed = hasInfix " .nsz " (xmlOf c);
        nightly = any (p: (p.pname or "") == "eden-nightly") c.user.packages;
      };
    expected = { listed = true; nightly = true; };
  };

  # ES-DE has no Switch 2 and no idea what a Lichii is: without the find rule
  # the launch fails, and without the alias the system has no theme.
  testSwitch2BorrowsFromTheSwitch = {
    expr =
      let c = evalConfig [{ modules.games.emulators = {
            enable = true; es-de.enable = true; romsDir = "/nas/roms"; systems.switch2 = {};
          }; }];
          rules = c.home.file."${c.modules.games.emulators.es-de.dataDir}/custom_systems/es_find_rules.xml".text;
      in {
        installed = any (p: (p.pname or "") == "lichii") c.user.packages;
        found = hasInfix ''<emulator name="LICHII">'' rules;
        themed = hasInfix "<theme>switch</theme>" (xmlOf c);
        path = hasInfix "<path>/nas/roms/switch2</path>" (xmlOf c);
      };
    expected = { installed = true; found = true; themed = true; path = true; };
  };

  # A typo in a command's %EMULATOR_X% is otherwise a launch-time error.
  # Asserted by count against the good case, never by message.
  testUnknownEmulatorFailsAnAssertion = {
    expr =
      let c = evalConfig [{ modules.games.emulators = {
            enable = true; romsDir = "/nas/roms";
            systems.ps2.command = "%EMULATOR_PCSX3% %ROM%";
          }; }];
          failing = c: length (filter (a: !a.assertion) c.assertions);
      in failing c > failing on;
    expected = true;
  };

  # RomMix only knows Eglantine, so Lichii has to be on its PATH under that
  # name, and Lichii's saves where it expects Eglantine's.
  testRomMixTakesLichiiForEglantine = {
    expr =
      let eval = systems: evalConfig [{ modules.games.emulators = {
            enable = true; rommix.enable = true; romsDir = "/nas/roms"; inherit systems;
          }; }];
          shimmed = c: any (p: hasInfix "eglantine-is-lichii" (p.buildCommand or "")) c.user.packages;
          linked = c: c.home.dataLink ? eglantine;
          with2 = eval { switch2 = {}; };
          without = eval { switch = {}; };
      in {
        shim = shimmed with2;
        saves = hasSuffix "/lichii" (with2.home.dataLink.eglantine or "");
        otherwise = shimmed without || linked without;
      };
    expected = { shim = true; saves = true; otherwise = false; };
  };
}
