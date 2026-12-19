# test/nixos/modules/wm/noctalia.nix --- tests for modules/wm/noctalia.nix
#
# config/noctalia/*.toml is included live; the module only generates what needs
# a host fact. These tests read the merged settings attrset back -- the very
# thing the TOML is generated from -- so nothing has to be built. What's here
# is the plumbing that fails silently: a widget dropped from a lane, a plugin
# gate that never opens, a monitor key that pins the shell to nothing.

{ evalConfig, evalConfig', mkHey, lib, flake, system, dir, ... }:

with lib;
let
  noctalia = monitors: extra: evalConfig ([{
    modules.wm.desktop = "niri";
    modules.wm.niri.monitors = monitors;
  }] ++ extra);

  settings = monitors: extra:
    (noctalia monitors extra).modules.wm.noctalia.settings;

  # The shape of a real host: one primary, one spare, one disabled.
  three = [
    { output = "DP-1"; }
    { output = "DP-2"; primary = true; }
    { output = "HDMI-A-1"; off = true; }
  ];
  base = settings three [];

  # Every plugin gate open at once.
  gatesOpen = [{
    programs.kdeconnect.enable = true;
    programs.gamemode.enable = true;
    modules.profiles.hardware = [ "printer/wireless" "pc/laptop" ];
  }];

  # A host with no primary at all.
  noPrimary = settings [{ output = "DP-1"; }] [];

  # Every widget a bar places, wherever it places it: the three lanes, then the
  # members of each capsule group. `group:<id>` is plumbing, not a widget.
  # Which lane a widget sits in -- or whether it's in a group at all -- is the
  # GUI's business and changes every time I reorganize, so nothing below may
  # name a lane of the real bar.
  placedIn = main:
    filter (w: !hasPrefix "group:" w)
      (concatLists ([ (main.start or []) (main.center or []) (main.end or []) ]
                    ++ map (g: g.members) (main.capsule_group or [])));

  # The lane filter, run over noctalia.d's bar instead of mine. What's on the
  # real bar is the GUI's business, and a test that leans on it breaks every
  # time I rearrange -- or passes vacuously once I take the widget it probed
  # off the bar.
  fixture = extra: (evalConfig' (mkHey { dir = toString ./noctalia.d; }) ([{
    modules.wm.desktop = "niri";
  }] ++ extra)).modules.wm.noctalia.settings.bar.main;
  groupsOf = main: listToAttrs (map (g: nameValuePair g.id g.members) (main.capsule_group or []));
in {
  ## The shell.

  # The module reads its hook list out of flake.inputs.noctalia's source, and
  # theme.nix its color tokens, so the shell that runs has to be built from
  # that one. A fallback to nixpkgs' noctalia would be parsed against the
  # wrong headers. Compared by src rather than outPath so a host override that
  # merely patches the package still passes. (The src is a cleanSourceWith set
  # carrying a filter function, and functions never compare equal, hence the
  # .outPath.)
  testShellIsTheOneWhoseSourceIsParsed = {
    expr = (noctalia [{}] []).programs.noctalia.package.src.outPath
           == flake.inputs.noctalia.packages.${system}.default.src.outPath;
    expected = true;
  };

  # The baseline is config/noctalia/ off config.hey.configDir, the live
  # checkout, so edits need no rebuild. Only the shape is pinned; where the
  # checkout is belongs to modules/hey.nix's suite.
  testBaselineIsIncludedFromTheConfigDir = {
    expr = any (hasSuffix "/config/noctalia/") base.include.files;
    expected = true;
  };

  ## What the primary monitor pins.

  # Bars spawn on every output, so every monitor but the primary is named and
  # switched off; notifications are named onto the primary. The lock screen
  # covers every output (no `lockscreen.monitors`, which Noctalia reads as
  # "all"), but Noctalia also draws a login box on any locked output that hasn't
  # declared one, so the other outputs each get one switched off. A host with no
  # primary must leave all of these keys off rather than pin them to nothing.
  testPrimaryMonitorPinsTheShell =
    let loginBoxes = filterAttrs (k: _: hasPrefix "lockscreen-login-box@" k)
          base.lockscreen_widgets.widget;
    in {
      expr = {
        barOff    = attrNames base.bar.main.monitor;
        lock      = base ? lockscreen;
        toasts    = base.notification.monitors;
        loginBox  = mapAttrs (_: w: { inherit (w) output; enabled = w.enabled or true; }) loginBoxes;
        # And nothing of the sort without one.
        unpinned  = filter (k: noPrimary ? ${k}) [ "lockscreen" "notification" "lockscreen_widgets" ]
                    ++ optional (noPrimary.bar.main ? monitor) "bar";
      };
      expected = {
        barOff = [ "DP-1" "HDMI-A-1" ];
        lock = false;
        toasts = [ "DP-2" ];
        loginBox = {
          "lockscreen-login-box@DP-2"    = { output = "DP-2";    enabled = true; };
          "lockscreen-login-box@DP-1"    = { output = "DP-1";    enabled = false; };
          "lockscreen-login-box@HDMI-A-1" = { output = "HDMI-A-1"; enabled = false; };
        };
        unpinned = [];
      };
    };

  ## The bar.

  # A widget's type names its plugin. Widgets whose plugin this host never
  # installs are dropped rather than left on the bar as dead entries; built-in
  # widgets have no plugin and must survive the filter regardless.
  testBarDropsWidgetsWhosePluginIsNotInstalled =
    let off = fixture [];
        on = fixture [{ programs.kdeconnect.enable = true; }];
    in {
      expr = {
        off     = elem "phone" (placedIn off);
        on      = elem "phone" (placedIn on);
        builtIn = elem "clock" (placedIn off);
      };
      expected = { off = false; on = true; builtIn = true; };
    };

  # A group emptied by the filter has to leave its lane too, or the lane names a
  # group:<id> that no longer exists.
  testBarGroupsLoseMembersNotTheirPlace =
    let main = fixture []; in {
      expr = {
        groups = groupsOf main;
        start = main.start;
      };
      expected = {
        groups = { mixed = [ "clock" ]; };
        start = [];
      };
    };

  # The one built-in widget that needs the same treatment for the opposite
  # reason: it has no plugin to gate it and no setting to hide itself, so a host
  # with no radio would carry a disconnected glyph forever.
  testBarDropsNetworkWidgetWithoutWifi = {
    expr = {
      withoutWifi = elem "network" (placedIn (fixture []));
      withWifi    = elem "network" (placedIn (fixture [{
        modules.profiles.hardware = [ "wifi" ];
      }]));
    };
    expected = { withoutWifi = false; withWifi = true; };
  };

  ## Plugins.

  # Each gate answers for its own plugin. The two that read
  # modules.profiles.hardware match on a prefix, the way the hardware profiles
  # they shadow do: "printer/wireless" is still a printer, so an exact-match
  # gate would quietly miss it. udiskie rides services.udisks2, which
  # modules/system/fs.nix turns on, so it's the one gate open by default.
  # performance-plus rides gamemode, which only modules/games/gamemode.nix turns on.
  testPluginsFollowTheirGates =
    let enabled = extra: (settings three extra).plugins.enabled;
        on = enabled gatesOpen;
        noFs = enabled [{ modules.system.fs.enable = false; }];
        gated = [ "icefish/phone-connect" "andrewdems/printers" "8bury/lid-guard"
                  "detluck/performance-plus" ];
    in {
      expr = {
        gated = filter (p: elem p base.plugins.enabled) gated;
        opened = filter (p: !elem p on) gated;
        udiskie = [ (elem "aristides/udiskie" base.plugins.enabled)
                    (elem "aristides/udiskie" noFs) ];
      };
      expected = { gated = []; opened = []; udiskie = [ true false ]; };
    };

  # config/niri/hooks/on-gamemode.zsh toasts through the OSD on the way in, and
  # performance-plus defaults to switching the OSD off and clearing toasts on
  # the way in. The pins have to hold with the plugin on, which is when they
  # matter; a host override is the only thing meant to move them.
  testPerformancePlusKeepsTheOsd =
    let s = (settings three gatesOpen).plugin_settings."detluck/performance-plus";
    in {
      expr = { inherit (s) disable_osd clear_notifications; };
      expected = { disable_osd = false; clear_notifications = false; };
    };

  # My own plugins are the ones that aren't fetched: they sit under the same
  # live config dir the baseline is included from, so a Luau edit is a hot
  # reload rather than a rebuild.
  #
  # `none` is the canary: written as a filter over `hey/*`, every assertion here
  # would pass just as loudly with no local plugins left to check.
  testLocalPluginsAreServedFromTheConfigDir =
    let plugins = (noctalia three []).modules.wm.noctalia.plugins;
        mine = filter (hasPrefix "hey/") (attrNames plugins);
    in {
      expr = {
        none    = mine == [];
        disabled = filter (p: !elem p base.plugins.enabled) mine;
        inStore = filter
          (p: !hasPrefix (head base.include.files) (toString plugins.${p}.src)) mine;
      };
      expected = { none = false; disabled = []; inStore = []; };
    };

  # `[widget.<id>].type` is where a bar entry names its plugin, and a typo there
  # (or a plugin renamed out from under it) drops the widget without a word --
  # the filter above can't tell it from a plugin this host skips on purpose. So
  # every plugin my real bar names has to be one the module declares, whatever
  # I've put on the bar and wherever. (With every gate open, since the
  # hardware-gated ones are declared behind an mkIf.)
  testBarNamesOnlyDeclaredPlugins =
    let bar = fromTOML (readFile "${dir}/config/noctalia/bar.toml");
        declared = (noctalia three gatesOpen).modules.wm.noctalia.plugins;
        named = filter (hasInfix "/") (catAttrs "type" (attrValues (bar.widget or {})));
    in {
      expr = filter (t: !(declared ? ${head (splitString ":" t)})) named;
      expected = [];
    };

  ## Hooks.

  # Every event hands off to the hook wearing its name in hey's spelling
  # (underscores to hyphens), so a handler is a file in a hooks/ dir and the
  # meaning is never repeated here. The list is Noctalia's, not mine, and the
  # module throws if upstream moves it -- so all that's pinned is that every
  # handler on disk still has an event to answer. A handler for an event
  # upstream renamed is a file nothing fires, and nothing says so. The hooks hey
  # fires itself (reload, suspend, ...) aren't Noctalia's to know about.
  testHooksHandOffToHeyByName =
    let
      fromHey = [ "reload" "gamemode" "suspend" "wakeup" "timer_elapsed" ];
      configDir = "${dir}/config";
      hooksDirs = concatMap (app:
        let d = "${configDir}/${app}/hooks";
        in optional (builtins.pathExists d) d) (attrNames (builtins.readDir configDir));
      handled = unique (concatMap (d:
        map (f: replaceStrings [ "-" ] [ "_" ] (removeSuffix ".zsh" (removePrefix "on-" f)))
          (filter (hasPrefix "on-") (attrNames (builtins.readDir d)))) hooksDirs);
    in {
      expr = {
        spelled = all (name:
            hasSuffix "/bin/hey hook -f on-${replaceStrings [ "_" ] [ "-" ] name}" base.hooks.${name})
          (attrNames base.hooks);
        none = handled == [];
        unanswered = filter (x: !(base.hooks ? ${x})) (subtractLists fromHey handled);
      };
      expected = { spelled = true; none = false; unanswered = []; };
    };

  ## The handoff.

  # The udev rule and the template it instantiates are two strings that have to
  # agree. If they drift the hold never starts, and the only symptom is the
  # login blink quietly coming back.
  testDrmHoldRuleNamesARealUnit =
    let c = noctalia three [{ modules.wm.plymouth.enable = true; }];
        m = match ".*SYSTEMD_WANTS[^\n]*\"([a-z-]+@)%k\\.service\".*" c.services.udev.extraRules;
    in {
      expr = m != null && c.systemd.services ? ${head m};
      expected = true;
    };

  # The first fd to open a card node is handed DRM master. plymouth is what
  # beats the hold to it; without plymouth the hold is master and the greeter
  # gets EBUSY on the GPU (lomein, 2026-10-17). So no plymouth, no hold.
  testDrmHoldNeedsPlymouth =
    let c = noctalia three [];
    in {
      expr = hasInfix "hey-drm-hold" c.services.udev.extraRules
          || c.systemd.services ? "hey-drm-hold@";
      expected = false;
    };

  # The greeter takes the shell's appearance over pkexec; nixpkgs' module writes
  # the polkit rule from passwordlessSyncUsers. What's pinned is that the rule
  # names me, or every wallpaper change at login asks for a password.
  testGreeterSyncsAppearanceWithoutAPrompt =
    let c = noctalia three [];
        rule = c.security.polkit.extraConfig;
    in {
      expr = hasInfix "org.noctalia.greeter.sync-appearance" rule
          && hasInfix "\"${c.user.name}\"" rule;
      expected = true;
    };

  # services.displayManager.autoLogin is a no-op to nixpkgs' greetd module; the
  # wm module is what turns it into an initial_session. What's pinned is that
  # the session command is the WM's own and that greetd stops restarting -- with
  # initial_session, every restart would be another login.
  testAutoLoginSkipsTheGreeter =
    let c = noctalia three [{
          services.displayManager.autoLogin = { enable = true; user = "me"; };
        }];
        off = noctalia three [];
    in {
      expr = {
        user = c.services.greetd.settings.initial_session.user;
        command = c.services.greetd.settings.initial_session.command == c.modules.wm.session.command;
        restart = c.services.greetd.restart;
        otherwise = off.services.greetd.settings ? initial_session;
      };
      expected = { user = "me"; command = true; restart = false; otherwise = false; };
    };

  ## Overrides.

  # Everything generated is mkDefault'd leaf by leaf, so a host overriding one
  # key leaves its siblings standing. mkDefault over the tree as a whole would
  # take the battery hooks down with the theme one here.
  testHostOverridesOneLeafWithoutDroppingItsSiblings =
    let s = settings three [{
          modules.wm.noctalia.settings.hooks.colors_changed = "true";
        }];
    in {
      expr = {
        overridden = s.hooks.colors_changed;
        sibling = hasSuffix "hook -f on-battery-charging" s.hooks.battery_charging;
      };
      expected = { overridden = "true"; sibling = true; };
    };
}
