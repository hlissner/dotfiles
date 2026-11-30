#!/usr/bin/env janet
# List non-Steam shortcuts on HOST (or here).
#
# SYNOPSIS:
#   hey .steamos ls [HOST] [-n]
#
# DESCRIPTION:
#   Use this to look up shortcuts before you `hey .steamos {push,pull,rm}` them.
#   Displays one shortcut per row: name, appid, exe, whether its Proton prefix
#   exists (pfx), and which custom art it has (g=grid h=hero l=logo b=banner
#   i=icon; local only). HOST's list comes straight from shortcuts.vdf. `romm`
#   is a special target that lists the Windows ROMs push installs from (arc:
#   whether it's an archive push can unpack). An Android HOST (GameNative) is
#   `hey .retroid ls`'s.
#
# OPTIONS:
#   -n, --names
#     Names only, one per line. What the completion reads.
#
# ARGUMENTS:
#   1 HOST @ssh-host

(use hey)
(use sh)
(import hey/steamos)
(import hey/romm)

(def- art-letters {0 "g" 1 "h" 2 "l" 3 "b" 4 "i"})

(defn- local-rows []
  (def dir (steamos/steam-dir))
  (def uid (steamos/user-id dir))
  (seq [s :in (steamos/local-shortcuts)]
    {:name (s :name) :appid (s :appid) :exe (s :exe-path)
     :pfx (path/directory? (steamos/prefix-dir dir (s :appid)))
     :art (string/join (map |(art-letters ($0 :type))
                            (steamos/artwork dir uid (s :appid) (s :icon))))}))

(defn- remote-rows [host]
  (def shortcuts (steamos/remote-shortcuts host))
  # One trip for every prefix, not one per shortcut. The trailing : because
  # the last test failing isn't ssh failing, which is what I'm asking about.
  (def out @"")
  (unless ($? ssh ,;(ssh-to host)
              ,(string "for a in " (string/join (map |(string ($0 :appid)) shortcuts) " ")
                       "; do test -d " steamos/remote-steam-dir "/steamapps/compatdata/$a/pfx && echo $a; done; :")
              > ,out > [stderr :null])
    (echof :warn "Couldn't ask %s which prefixes it has; the pfx column is a guess" host))
  (def present (string/split "\n" (string out)))
  (seq [s :in shortcuts]
    {:name (s :name) :appid (s :appid) :exe (s :exe-path)
     :pfx (truthy? (index-of (string (s :appid)) present))
     :art ""}))

(defn- romm-rows []
  (seq [r :in (romm/roms)]
    {:name (r :name) :appid (r :id) :exe (r :file)
     :pfx (steamos/archive? (r :file)) :pfx-label "arc" :art ""}))

(defmain [_ host &opts names? [-n --names]]
  (steamos/print-rows
    (if (nil? host)
      (local-rows)
      (case (steamos/host-kind host)
        :romm (romm-rows)
        (remote-rows host)))
    names?))
