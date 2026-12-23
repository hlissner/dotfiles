# modules/games/emulators/rommix.nix
#
# ES-DE plays what's on the NAS. RomMix plays what's in RomM and sends saves and
# playtime back, which is what Argosy and RommDeck do on the handhelds. It finds
# emulators with `command -v`, so whatever ./default.nix put on PATH is all the
# setup it gets; no flatpaks, and nothing it downloads itself.

{ self, lib, config, pkgs, ... }:

with lib;
with self.lib;
let cfg = config.modules.games.emulators.rommix;
    library = config.modules.games.emulators.romsDir;
    systems = config.modules.games.emulators.systems;
    switch2 = systems ? switch2;

    # Settings, credentials and logs. The ROM folder is always $ROMMIX_HOME/roms,
    # with no setting of its own, hence the link below.
    root = "${config.home.dataDir}/rommix";

    # It mkdir's the ROM folder at startup and dies on a dangling link. And the
    # Steam half is the same story as ES-DE's wrapper: stay on XWayland so the
    # emulators it starts get steam input.
    rommix = mkWrapper self.packages.rommix ''
      wrapProgram $out/bin/rommix \
        --set ROMMIX_HOME "${root}" \
        --run 'mkdir -p "${cfg.romsDir}"' \
        --run 'if [ -n "$SteamGameId" ]; then unset WAYLAND_DISPLAY; set -- --ozone-platform=x11 "$@"; fi' \
        ${concatMapStringsSep " " (s: "--prefix PATH : ${s}/bin") shims}
    '';

    # Neither RomMix nor Recomp Launcher takes a command to launch through (the
    # latter's %command% only lets env vars in front). But RomMix runs whatever
    # answers to an emulator's name, so the ones I want in a gamescope answer
    # with this in front. Unless I'm already in one: they don't nest.
    steam = config.modules.games.steam.enable;
    through = ''
      run=()
    '' + optionalString steam ''
      run=(gamemoderun)
      if [ -z "''${GAMESCOPE_WAYLAND_DISPLAY:-}" ]; then run+=(gamescope-fit --); fi
    '';
    shim = name: pkg: pkgs.writeShellScriptBin name ''
      ${through}
      exec "''${run[@]}" ${getExe' pkg name} "$@"
    '';
    shims = optional switch2 eglantine ++ optionals steam (
      optional (systems ? switch) (shim "eden" self.packages.eden-nightly)
      ++ optional (systems ? ps3) (shim "rpcs3" pkgs.rpcs3));

    # Its registry (0.27.0) has one Switch 2 emulator, Eglantine, and no way to
    # add another. Lichii is Eglantine's fork: same flags, same NAND tree. So
    # here it answers to its parent's name, and so does its data dir (below),
    # or RomMix syncs saves out of a folder nothing writes to. It'll only ever
    # hand over a .nup, mind.
    #
    # Its second job: a game Recomp Launcher has a recomp of goes there instead.
    # Its --play doesn't return until the game does, which is all RomMix asks
    # of an emulator. Nothing in its library says "this recomp is that title",
    # so the tell is the dump I set the recomp up from (the title id is in its
    # file name), or a title id among the checks its manifest runs on one.
    #
    # The recomp's save folder is linked in where Lichii's was, not copied back
    # and forth: a copy means two sides, and the stale one wins the day I
    # forget which I played last. Linked, RomMix also picks up what I played
    # from Recomp Launcher behind its back.
    eglantine = pkgs.writeShellApplication {
      name = "eglantine";
      runtimeInputs = with pkgs; [ coreutils jq ];
      text = ''
        lichii=${getExe self.packages.lichii}
      '' + through + optionalString config.modules.games.recomp.enable ''
        data=${escapeShellArg config.home.dataDir}
        nand=$data/lichii/nand/user

        rom="" prev=""
        for arg in "$@"; do
          if [ "$prev" = -g ]; then rom=$arg; fi
          prev=$arg
        done
        title=""
        if [[ ''${rom##*/} =~ \[([0-9A-Fa-f]{16})\] ]]; then title=''${BASH_REMATCH[1]^^}; fi

        # One line per place a matching recomp might keep its saves, in its
        # manifest's order: ID, a path that has to exist (or nothing), the place.
        places() {
          jq -r --arg title "$title" --arg config ${escapeShellArg config.home.configDir} --arg local "$data" '
            def fill($install): gsub("\\{install\\}"; $install) | gsub("\\{config\\}"; $config) | gsub("\\{local\\}"; $local);
            .installed | to_entries[] | .key as $id | .value
            | select(.path and .set_up)
            | select(
                any(.setup_inputs // {} | .. | strings; ascii_upcase | contains("[\($title)]")) or
                any(.release_file.inputs // [] | .[] | .check? // empty | .. | strings; ascii_upcase == $title))
            | .path as $install | .release_file.folders.saves // [] | .[]
            | [$id, (.if // "" | fill($install)), (.path | fill($install))] | @tsv
          ' "$data/com.recomplauncher.app/library.json" 2>/dev/null || true
        }

        id="" target=""
        if [ -n "$title" ]; then
          while IFS=$'\t' read -r found cond place; do
            id=''${id:-$found}
            if [ "$found" != "$id" ] || [[ $cond$place == *"{"* ]]; then continue; fi
            if [ -e "''${cond:-$place}" ] && [ -d "$place" ]; then target=$place; break; fi
          done < <(places)
        fi

        if [ -n "$id" ]; then
          # A Switch recomp keeps a profile folder over its saves, as the NAND does.
          shopt -s nullglob
          inside=("$target"/*)
          if [ ''${#inside[@]} -eq 1 ] && [[ -d ''${inside[0]} && ''${inside[0]##*/} =~ ^[0-9A-Fa-f]{32}$ ]]; then
            target=''${inside[0]}
          fi

          # Its save layout moved: Lichii still plays it, and I'd rather that
          # than a link to a guess.
          if [ -z "$target" ]; then
            echo >&2 "eglantine: can't tell where $id keeps its saves; leaving $title to Lichii"
            exec "''${run[@]}" "$lichii" "$@"
          fi

          for profile in "$nand"/save/0000000000000000/*/; do
            link=$profile$title
            if [ "$(readlink "$link" 2>/dev/null)" = "$target" ]; then continue; fi
            if [ -d "$link" ] && [ ! -L "$link" ]; then
              # Outside save/, or Lichii lists the backup as a title of its own.
              backup=$nand/save.pre-recomp/$(basename "$profile")/$title
              if [ -e "$backup" ]; then
                echo >&2 "eglantine: $link is a real folder again, and $backup is taken. Sort those out first."
                exit 1
              fi
              mkdir -p "''${backup%/*}"
              mv "$link" "$backup"
            fi
            ln -sfn "$target" "$link"
          done

          exec "''${run[@]}" ${getExe pkgs.recomplauncher} --play "$id"
        fi
      '' + ''
        exec "''${run[@]}" "$lichii" "$@"
      '';
    };
in {
  options.modules.games.emulators.rommix = with types; {
    enable = mkBoolOpt false;
    romsDir = mkOpt str "${config.home.dir}/games";
  };

  config = mkIf cfg.enable {
    assertions = [{
      # That tree is RomM's own library, and RomMix deletes what it uninstalls.
      assertion = library == "" || !(hasPrefix "${library}/" "${cfg.romsDir}/");
      message = "modules.games.emulators.rommix.romsDir can't live in emulators.romsDir (${library})";
    }];

    user.packages = [ rommix ];
    modules.games.sunshine.apps.RomMix = {
      cmd = "${rommix}/bin/rommix";
      appId = "rommix";
      # Upstream has an icon and no poster, so the one is made of the other.
      image = pkgs.runCommand "rommix-cover.png" { nativeBuildInputs = [ pkgs.imagemagick ]; } ''
        magick -size 600x900 gradient:'#1b2436-#0b0e15' \
          \( ${self.packages.rommix}/share/icons/hicolor/512x512/apps/rommix.png -resize 360x360 \) \
          -gravity center -geometry +0-100 -composite \
          -font ${pkgs.dejavu_fonts}/share/fonts/truetype/DejaVuSans-Bold.ttf -pointsize 68 -fill white \
          -annotate +0+180 RomMix -depth 8 $out
      '';
    };
    modules.games.steam.dirs = [
      root cfg.romsDir
      "${config.home.configDir}/rommix"
      "${config.home.dataDir}/eglantine"
    ];

    home.dataLink = { "rommix/roms" = cfg.romsDir; }
      // optionalAttrs switch2 { "eglantine" = "${config.home.dataDir}/lichii"; };
  };
}
