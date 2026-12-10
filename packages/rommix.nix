# packages/rommix.nix --- RomMix, from upstream's AppImage
#
# A Big Picture frontend for a RomM server. It's Electron, and upstream's NixOS
# advice is nix-ld plus thirty libraries, then the same list again for Steam's
# FHS env. appimageTools' own FHS env is that list already, and nests inside
# Steam's like es-de's does. Unpacked, there's no $APPIMAGE, so its self-updater
# stands down instead of trying to overwrite the store.

{ lib, appimageTools, fetchurl, ... }:

appimageTools.wrapType2 rec {
  pname = "rommix";
  version = "0.27.0";

  src = fetchurl {
    url = "https://github.com/leclercb/rommix/releases/download/v${version}/RomMix-x86_64.AppImage";
    hash = "sha256-gWTy6a45+LbaAYXG79IL3P2j6i9oY4iBvOvQBMU5I7E=";
  };

  extraInstallCommands =
    let contents = appimageTools.extract { inherit pname version src; };
    in ''
      install -Dm444 ${contents}/be.bl_it.RomMix.desktop -t $out/share/applications
      substituteInPlace $out/share/applications/be.bl_it.RomMix.desktop \
        --replace-fail 'Exec=AppRun' 'Exec=rommix'
      install -Dm444 ${contents}/usr/share/icons/hicolor/512x512/apps/rommix.png \
        -t $out/share/icons/hicolor/512x512/apps
    '';

  meta = {
    description = "Big Picture frontend for a RomM server, with save and playtime sync";
    homepage = "https://github.com/leclercb/rommix";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "rommix";
  };
}
