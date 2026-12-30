# modules/games/emulators/_systems.nix
#
# ES-DE's definitions (resources/systems/linux/es_systems.xml, 3.5.0), cut down
# to the command I want first. ./default.nix reads core/command to decide what
# to install; ./es-de.nix reads the rest.

let dolphin = "%INJECT%=%BASENAME%.esprefix %EMULATOR_DOLPHIN% -b -e %ROM%";
in {
  arcade = {
    fullname = "Arcade";
    extensions = ".acgame .arcadedef .cmd .CMD .desktop .gam .GAM .lindbergh .neo .NEO .sh .7z .7Z .zip .ZIP";
    core = "fbneo";
  };
  neogeo = {
    fullname = "SNK Neo Geo";
    extensions = ".neo .NEO .7z .7Z .zip .ZIP";
    core = "fbneo";
  };
  dos = {
    fullname = "DOS (PC)";
    extensions = ".bat .BAT .com .COM .conf .CONF .cue .CUE .dosz .DOSZ .exe .EXE .img .IMG .iso .ISO .7z .7Z .zip .ZIP";
    core = "dosbox-pure";
  };
  nes = {
    fullname = "Nintendo Entertainment System";
    extensions = ".3dsen .3DSEN .fds .FDS .nes .NES .unf .UNF .unif .UNIF .7z .7Z .zip .ZIP";
    core = "mesen";
  };
  snes = {
    fullname = "Nintendo SNES (Super Nintendo)";
    extensions = ".bin .BIN .bml .BML .bs .BS .bsx .BSX .dx2 .DX2 .fig .FIG .gd3 .GD3 .gd7 .GD7 .mgd .MGD .sfc .SFC .smc .SMC .st .ST .swc .SWC .7z .7Z .zip .ZIP";
    core = "snes9x";
  };
  genesis = {
    fullname = "Sega Genesis";
    extensions = ".32x .32X .68k .68K .bin .BIN .bms .BMS .chd .CHD .cue .CUE .gen .GEN .gg .GG .iso .ISO .m3u .M3U .md .MD .mdx .MDX .sg .SG .sgd .SGD .smd .SMD .sms .SMS .7z .7Z .zip .ZIP";
    core = "genesis-plus-gx";
  };
  gba = {
    fullname = "Nintendo Game Boy Advance";
    extensions = ".agb .AGB .bin .BIN .cgb .CGB .dmg .DMG .gb .GB .gba .GBA .gbc .GBC .gbx .GBX .sgb .SGB .7z .7Z .zip .ZIP";
    core = "mgba";
  };
  nds = {
    fullname = "Nintendo DS";
    extensions = ".app .APP .bin .BIN .nds .NDS .7z .7Z .zip .ZIP";
    core = "melonds";
  };
  n3ds = {
    fullname = "Nintendo 3DS";
    extensions = ".3ds .3DS .3dsx .3DSX .app .APP .axf .AXF .cci .CCI .cxi .CXI .zcci .ZCCI .zcxi .ZCXI .z3dsx .Z3DSX .elf .ELF";
    command = "%EMULATOR_AZAHAR% -f %ROM%";
  };
  n64 = {
    fullname = "Nintendo 64";
    extensions = ".AppImage .bin .BIN .d64 .D64 .desktop .n64 .N64 .ndd .NDD .sh .u1 .U1 .v64 .V64 .z64 .Z64 .7z .7Z .zip .ZIP";
    core = "mupen64plus";
  };
  saturn = {
    fullname = "Sega Saturn";
    extensions = ".bin .BIN .ccd .CCD .chd .CHD .cue .CUE .iso .ISO .m3u .M3U .mds .MDS .toc .TOC .7z .7Z .zip .ZIP";
    core = "beetle-saturn";
  };
  psx = {
    fullname = "Sony PlayStation";
    extensions = ".bin .BIN .cbn .CBN .ccd .CCD .chd .CHD .cue .CUE .ecm .ECM .exe .EXE .img .IMG .iso .ISO .m3u .M3U .mdf .MDF .mds .MDS .minipsf .MINIPSF .pbp .PBP .psexe .PSEXE .psf .PSF .toc .TOC .z .Z .znx .ZNX .7z .7Z .zip .ZIP";
    core = "beetle-psx-hw";
  };
  psp = {
    fullname = "Sony PlayStation Portable";
    extensions = ".chd .CHD .cso .CSO .elf .ELF .iso .ISO .pbp .PBP .prx .PRX .7z .7Z .zip .ZIP";
    core = "ppsspp";
  };
  dreamcast = {
    fullname = "Sega Dreamcast";
    extensions = ".cdi .CDI .chd .CHD .cue .CUE .dat .DAT .elf .ELF .gdi .GDI .iso .ISO .lst .LST .m3u .M3U .7z .7Z .zip .ZIP";
    core = "flycast";
  };
  ps2 = {
    fullname = "Sony PlayStation 2";
    extensions = ".bin .BIN .chd .CHD .ciso .CISO .cso .CSO .desktop .dump .DUMP .elf .ELF .gz .GZ .m3u .M3U .mdf .MDF .img .IMG .iso .ISO .isz .ISZ .ngr .NRG .zso .ZSO";
    command = "%EMULATOR_PCSX2% -batch -fullscreen %ROM%";
  };
  ps3 = {
    fullname = "Sony PlayStation 3";
    extensions = ".chd .CHD .desktop .iso .ISO .ps3 .PS3 .ps3dir .PS3DIR";
    command = "%EMULATOR_RPCS3% --no-gui %ROM%";
  };
  ps4 = {
    fullname = "Sony PlayStation 4";
    extensions = ".bin .BIN .ps4 .PS4";
    command = "%EMULATOR_SHADPS4% %ROM%";
  };
  gc = {
    fullname = "Nintendo GameCube";
    extensions = ".ciso .CISO .dff .DFF .dol .DOL .elf .ELF .gcm .GCM .gcz .GCZ .iso .ISO .json .JSON .m3u .M3U .rvz .RVZ .tgc .TGC .wad .WAD .wbfs .WBFS .wia .WIA .7z .7Z .zip .ZIP";
    command = dolphin;
  };
  wii = {
    fullname = "Nintendo Wii";
    extensions = ".ciso .CISO .dff .DFF .dol .DOL .elf .ELF .gcm .GCM .gcz .GCZ .iso .ISO .json .JSON .m3u .M3U .rvz .RVZ .tgc .TGC .wad .WAD .wbfs .WBFS .wia .WIA .7z .7Z .zip .ZIP";
    command = dolphin;
  };
  xbox = {
    fullname = "Microsoft Xbox";
    extensions = ".iso .ISO .xiso .XISO";
    command = "%INJECT%=%BASENAME%.esprefix %EMULATOR_XEMU% -dvd_path %ROM%";
  };
  xbox360 = {
    fullname = "Microsoft Xbox 360";
    extensions = ". .iso .ISO .xex .XEX .zar .ZAR";
    # ES-DE starts xenia in %EMUDIR% for a portable.txt install
    command = "%EMULATOR_XENIA% %INJECT%=%BASENAME%.commands %ROM%";
  };
  psvita = {
    fullname = "Sony PlayStation Vita";
    extensions = ".zip .ZIP";
    command = "%EMULATOR_VITA3K% %ROM%";
  };
  switch = {
    fullname = "Nintendo Switch";
    # ES-DE's list, plus the compressed pair. See packages/eden-nightly.nix.
    extensions = ".nca .NCA .nro .NRO .nso .NSO .nsp .NSP .nsz .NSZ .xci .XCI .xcz .XCZ";
    command = "%EMULATOR_EDEN% -f -g %ROM%";
  };
  # Not one of ES-DE's (as of 3.5.0), so it borrows the Switch's theme and
  # scraper platform, and ./es-de.nix has to say where Lichii is.
  switch2 = {
    fullname = "Nintendo Switch 2";
    alias = "switch";
    extensions = ".nca .NCA .nro .NRO .nso .NSO .nsp .NSP .nsz .NSZ .xci .XCI .xcz .XCZ";
    command = "%EMULATOR_LICHII% -f -g %ROM%";
  };
  pico8 = {
    fullname = "PICO-8 Fantasy Console";
    extensions = ".p8 .P8 .png .PNG";
    command = "%EMULATOR_PICO-8% -root_path %GAMEDIR% -run %ROM%";
  };
}
