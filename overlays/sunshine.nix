# overlays/sunshine.nix
#
# Patches for Sunshine to help it isolate a headless session (see
# modules/games/sunshine.nix):
#
# - `audio_sink` only decides what Sunshine records. Every session still makes
#   its pick the default sink, so (for example) sound playing on my desktop will
#   play through the stream. With this, the streaming clients will have an
#   isolated sound stream.
# - Gives keyboard, mouse and touchscreen (as uinput devices) a way to operate
#   independently of the input devices hooked up directly to the machine.
# - libseat's noop backend is the only one that works outside a logind session,
#   and it only knows seat0, i.e. my real keyboard.

final: prev: {
  sunshine = prev.sunshine.overrideAttrs (old: {
    patches = (old.patches or []) ++ [
      (final.writeText "sunshine-audio-sink-keeps-default.patch" ''
        --- a/src/audio.cpp
        +++ b/src/audio.cpp
        @@ -209,7 +209,7 @@
             }

             // Only the first to start a session may change the default sink
        -    if (!ref->sink_flag->exchange(true, std::memory_order_acquire)) {
        +    if (config::audio.sink.empty() && !ref->sink_flag->exchange(true, std::memory_order_acquire)) {
               // If the selected sink is different than the current one, change sinks.
               ref->restore_sink = ref->sink.host != *sink;
               if (ref->restore_sink) {
      '')
      (final.writeText "sunshine-input-phys.patch" ''
        --- a/third-party/libvirtualhid/src/platform/linux/uhid_backend.cpp
        +++ b/third-party/libvirtualhid/src/platform/linux/uhid_backend.cpp
        @@ -58,6 +58,7 @@
         #endif

         // lib includes
        +#include <cstdlib>
         #include <libevdev/libevdev-uinput.h>
         #include <libevdev/libevdev.h>

        @@ -1830,6 +1831,9 @@
               }

               libevdev_set_name(device.get(), profile.name.c_str());
        +      if (const char *phys = std::getenv("LIBVIRTUALHID_PHYS")) {
        +        ::ioctl(fd, UI_SET_PHYS, phys);
        +      }
               const auto xbox_360 = profile.gamepad_kind == GamepadProfileKind::xbox_360;
               const auto xbox_one = profile.gamepad_kind == GamepadProfileKind::xbox_one;
               const auto xbox_series = profile.gamepad_kind == GamepadProfileKind::xbox_series;
      '')
    ];
  });

  # LIBSEAT_BACKEND=noop LIBSEAT_NOOP_SEAT=seatN: a sway that reads seatN's
  # devices straight off /dev/input.
  sway-noop-seat = final.sway.override {
    sway-unwrapped = final.sway-unwrapped.override {
      wlroots_0_20 = final.wlroots_0_20.override {
        seatd = final.seatd.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            substituteInPlace libseat/backend/noop.c --replace-fail \
              'return "seat0";' \
              'return getenv("LIBSEAT_NOOP_SEAT") ? getenv("LIBSEAT_NOOP_SEAT") : "seat0";'
          '';
        });
      };
    };
  };
}
