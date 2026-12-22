# test/nixos/modules/games/sunshine.nix --- tests for modules/games/sunshine.nix
#
# nixpkgs builds Sunshine without CUDA, and on Linux NVENC rides on CUDA. Lose
# the override and nothing fails: Sunshine lands on libx264 and the stream is
# the stuttery mess I left Steam for. So the GPU profile and the build are
# pinned to each other, with the expectation read off the package's inputs.

{ evalConfig, lib, ... }:

with lib;
let
  on = hw: evalConfig [{
    modules.games.sunshine.enable = true;
    modules.profiles.hardware = hw;
  }];
  hasCuda = c: any (p: hasPrefix "cuda_cudart" (p.pname or "")) c.services.sunshine.package.buildInputs;
in {
  testNvencIsBuiltOnlyWhereThereIsAnNvidiaCard = {
    expr = { nvidia = hasCuda (on [ "gpu/nvidia" ]); other = hasCuda (on []); };
    expected = { nvidia = true; other = false; };
  };

  # Only the unit hands Sunshine its config. Started bare it still streams,
  # just the wrong monitor through the wrong capture, and says nothing. So
  # the launcher entry has to be mine, and has to outrank the package's.
  testTheLauncherStartsTheUnit = {
    expr =
      let c = on [];
          prio = p: p.meta.priority or lib.meta.defaultPriority;
          entry = findFirst (p: (p.name or "") == "dev.lizardbyte.app.Sunshine.desktop") null
            c.environment.systemPackages;
      in {
        startsUnit = entry != null && hasInfix "\nExec=systemctl --user start sunshine\n" entry.text;
        outranks = entry != null && prio entry < prio c.services.sunshine.package;
      };
    expected = { startsUnit = true; outranks = true; };
  };

  # Two Sunshines that share a port, a state file or a certificate don't fail,
  # they take turns being the one Moonlight can reach. And a sink that's named
  # but not made is a stream with no sound and a log that says so once.
  testHeadlessIsAnInstanceOfItsOwn = {
    expr =
      let c = evalConfig [{ modules.games.sunshine = { enable = true; headless.enable = true; }; }];
          main = c.services.sunshine.settings;
          hl = c.modules.games.sunshine.headless;
          ports = p: map (o: p + o) [ (-5) 0 1 21 9 10 11 13 ];
          sinks = map (o: o.args."node.name")
            (concatMap (f: f."context.objects" or []) (attrValues c.services.pipewire.extraConfig.pipewire));
      in {
        portsOverlap = intersectLists (ports main.port) (ports hl.settings.port);
        # Relative, they'd land in ~/.config/sunshine, on top of the other's.
        strays = filter (k: !hasPrefix "/" hl.settings.${k} || hasInfix "/sunshine/" hl.settings.${k})
          [ "file_state" "credentials_file" "pkey" "cert" ];
        sameName = main.sunshine_name == hl.settings.sunshine_name;
        sinkExists = elem hl.settings.audio_sink sinks;
        # What the unit tags its streams with is what the rule routes.
        tagged =
          let tag = head (splitString "=" c.systemd.user.services.sunshine-headless.environment.PULSE_PROP);
          in map (r: r.actions.update-props."target.object")
            (filter (r: any (m: m ? ${tag}) r.matches)
              (concatMap (f: f."stream.rules" or []) (attrValues c.services.pipewire.extraConfig.pipewire-pulse)));
        open = all (p: elem p c.networking.firewall.allowedTCPPorts)
          (concatMap (b: map (o: b + o) [ (-5) 0 21 ]) [ main.port hl.settings.port ]);
        # +1 is the web UI: pairing, and apps that are commands run as me.
        # Neither it nor the firewall should offer that to the LAN.
        uiOpen = intersectLists [ (main.port + 1) (hl.settings.port + 1) ] c.networking.firewall.allowedTCPPorts;
        uiOrigins = [ main.origin_web_ui_allowed hl.settings.origin_web_ui_allowed ];
      };
    expected = { portsOverlap = []; strays = []; sameName = false; sinkExists = true; tagged = [ "sunshine-headless" ]; open = true;
                 uiOpen = []; uiOrigins = [ "pc" "pc" ]; };
  };

  # Unpatched, Sunshine makes whatever it records the default sink for the
  # length of the session, and the desk's audio follows it into the stream.
  testNamingASinkLeavesTheDefaultAlone = {
    expr = any (p: hasInfix "audio-sink" (p.name or ""))
      (evalConfig [{ modules.games.sunshine = { enable = true; headless.enable = true; }; }])
        .services.sunshine.package.patches;
    expected = true;
  };

  testHeadlessIsOptIn = {
    expr = (on []).systemd.user.services ? sunshine-headless;
    expected = false;
  };

  # The launchers sign themselves up, so nothing here knows to miss one. And
  # the desk's Sunshine is the desk: a game in its list is a game on my screen.
  testLaunchersAddThemselvesToTheHeadlessList = {
    expr =
      let c = m: evalConfig [ m { modules.games.sunshine = { enable = true; headless.enable = true; }; } ];
          names = l: map (a: a.name) l;
          launchers = c { modules.games = { recomp.enable = true; emulators.rommix.enable = true; }; };
      in {
        bare = names (c {}).modules.games.sunshine.headless.applications;
        headless = names launchers.modules.games.sunshine.headless.applications;
        desk = names launchers.services.sunshine.applications.apps;
      };
    expected = { bare = []; headless = [ "RecompLauncher" "RomMix" ]; desk = [ "Desktop" ]; };
  };

  # Sunshine stamps its devices, udev sends the stamped ones to a seat, sway
  # reads that seat. Any two of the three disagreeing is a handheld whose
  # touchscreen either does nothing or moves my cursor.
  testMoonlightsInputGoesToItsOwnSeat = {
    expr =
      let c = input: evalConfig [{ modules.games.sunshine = { enable = true; headless = { enable = true; inherit input; }; }; }];
          on' = c true;
          units = on'.systemd.user.services;
          rules = on'.services.udev.extraRules;
          seat = units.sunshine-headless-sway.environment.LIBSEAT_NOOP_SEAT;
      in {
        stamped = hasInfix ''ATTRS{phys}=="${units.sunshine-headless.environment.LIBVIRTUALHID_PHYS}"'' rules;
        seated = seat != "seat0" && hasInfix ''ENV{ID_SEAT}="${seat}"'' rules;
        reads = hasInfix "libinput" units.sunshine-headless-sway.environment.WLR_BACKENDS;
        patched = any (p: hasInfix "input-phys" (p.name or "")) on'.services.sunshine.package.patches;
        # And without the seat, they'd be niri's.
        offMeansOff = (c false).modules.games.sunshine.headless.settings.keyboard or null;
      };
    expected = { stamped = true; seated = true; reads = true; patched = true; offMeansOff = "disabled"; };
  };
}
