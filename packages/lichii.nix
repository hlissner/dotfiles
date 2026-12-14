# packages/lichii.nix --- Lichii, from upstream's AppImage
#
# A Switch 2 emulator, forked off Eden by way of Eglantine, and "VERY
# experimental" in its author's own capitals. It moves too fast and vendors too
# much to build from source, so: the AppImage. Unlike Eden's this one is a plain
# linuxdeploy AppDir that expects the host's glibc and vulkan, which is what
# appimageTools' FHS env is for.
#
# Only from this repo's releases; lichii.org and friends are malware.

{ lib, appimageTools, fetchurl, ... }:

appimageTools.wrapType2 rec {
  pname = "lichii";
  version = "650";

  # A numbered build, not the `nightly` tag: that one's assets are replaced in
  # place, and the hash with them.
  src = fetchurl {
    url = "https://github.com/zortos293/Lichii/releases/download/build-${version}/lichii-linux-x86_64.AppImage";
    hash = "sha256-yzknskX5+djwMN3mBVlC3k0UoR8WJCoxX46eHd3INZ4=";
  };

  extraInstallCommands =
    let contents = appimageTools.extract { inherit pname version src; };
        id = "io.github.zortos293.lichii";
    in ''
      install -Dm444 ${contents}/${id}.desktop -t $out/share/applications
      install -Dm444 ${contents}/usr/share/icons/hicolor/256x256/apps/${id}.png \
        -t $out/share/icons/hicolor/256x256/apps
      # The AppImage ships no udev rules. This is all of dist/72-eden-input.rules
      # (still Eden's name): hidraw for pads, and the Switch 2's own over USB.
      mkdir -p $out/lib/udev/rules.d
      cat > $out/lib/udev/rules.d/72-lichii-input.rules <<'EOF'
      KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ENV{ID_INPUT_JOYSTICK}=="1", MODE="0660", TAG+="uaccess"
      SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="057e", ATTR{idProduct}=="2066|2067|2069|2073", MODE="0660", TAG+="uaccess"
      EOF
    '';

  meta = {
    description = "Experimental Switch 2 emulator, forked from Eden and Eglantine";
    homepage = "https://github.com/zortos293/Lichii";
    license = lib.licenses.gpl3Plus;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "lichii";
  };
}
