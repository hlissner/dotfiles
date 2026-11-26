# packages/eden-nightly.nix --- Eden, from upstream's nightly AppImage
#
# nixpkgs' eden is the last release (0.2.1, 2026-06), which predates the NCZ
# block decompressor, and master has since moved to SDL3 and grown a handful of
# in-house libraries nixpkgs doesn't carry. So: the AppImage, until a release
# catches up. It's a sharun bundle (own ld.so, own mesa, and it already knows
# about /run/opengl-driver), so it needs no FHS sandbox around it.

{ lib, stdenvNoCC, fetchurl, makeWrapper, dwarfs, ... }:

let # From https://git.eden-emu.dev/eden-ci/nightly/releases. GitHub's
    # Eden-CI/Nightly has been DMCA'd since 2026-03.
    tag = "v1795491592.b5d668560b";
    rev = lib.last (lib.splitString "." tag);

    # REVIEW: Six libarchive-format tests abort on nixpkgs d4f25a3, and nothing
    #   caches the result. Drop once pkgs.dwarfs builds on its own.
    dwarfs' = dwarfs.overrideAttrs (o: {
      env = o.env // {
        GTEST_FILTER = o.env.GTEST_FILTER + ":dwarfs/dwarfsextract_format_test.basic/*";
      };
    });
in stdenvNoCC.mkDerivation {
  pname = "eden-nightly";
  version = "0.2.1-unstable-2026-11-24";

  src = fetchurl {
    url = "https://nightly.eden-emu.dev/${tag}/Eden-Linux-${rev}-amd64-gcc-standard.AppImage";
    hash = "sha256-nu45TJU2mL5tnsSvAnz3aW0YetBKiEVXGDlvq5PdNc8=";
  };

  nativeBuildInputs = [ makeWrapper dwarfs' ];
  dontUnpack = true;
  # Everything in there is prebuilt against the ld.so beside it. Hands off.
  dontFixup = true;

  # The payload is DwarFS, not squashfs, so appimageTools can't open it. And
  # bin/eden rather than AppRun: that one only adds a self-updater and a pile
  # of Debian driver triage on top.
  installPhase = ''
    app=$out/opt/eden
    mkdir -p $app
    dwarfsextract -i $src -O auto -o $app
    for bin in eden eden-cli; do
      makeWrapper $app/bin/$bin $out/bin/$bin
    done
    install -Dm444 $app/dev.eden_emu.eden.desktop -t $out/share/applications
    install -Dm444 $app/dev.eden_emu.eden.svg -t $out/share/icons/hicolor/scalable/apps
    # The AppImage ships no udev rules. This is all of master's
    # dist/72-eden-input.rules.
    mkdir -p $out/lib/udev/rules.d
    echo 'KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ENV{ID_INPUT_JOYSTICK}=="1", MODE="0660", TAG+="uaccess"' \
      > $out/lib/udev/rules.d/72-eden-input.rules
  '';

  meta = {
    description = "Switch 1 emulator derived from Yuzu and Sudachi (nightly build)";
    homepage = "https://eden-emu.dev/";
    license = lib.licenses.gpl3Plus;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "eden";
  };
}
