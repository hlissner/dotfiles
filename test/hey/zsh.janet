#!/usr/bin/env janet

(use judge)
(use sh)
(import hey)

# Ensure zsh helpers are available to these tests.
(def- autoload-hey
  (let [dir (hey/path :lib "zsh")]
    (string "fpath=( " dir " ); autoload -Uz ${fpath[1]}/hey.*(.:t); \"$@\"")))

(defmacro zsh [& args]
  ~(,(first args) zsh -c ,autoload-hey "hey-test"
    ,(string (get args 1)) ,;(slice args 2)))

(deftest hey.requires
  (test (zsh $? hey.requires zsh bash sh) true)
  (test (zsh $? hey.requires zsh bash doesnotexist > [stderr :null]) false))

(deftest hey.rom.magic
  (def f (hey/path/join (os/getenv "TMPDIR" "/tmp") (string "hey-magic-" (os/getpid))))
  (spit f "\x7fPKG and the rest")
  (defer (os/rm f)
    (test (zsh $<_ hey.rom.magic ,f) "7f504b47")
    (test (zsh $<_ hey.rom.magic ,f 6) "7f504b472061")))

# wm.d's noctalia, notify-send and systemd-run stand-ins, which log their argv.
(def- stubs (hey/path :test "hey/wm.d/bin"))
(def- stub-log
  (let [dir (hey/path :runtime "test.d")]
    (os/mkdir (hey/path :runtime))
    (os/mkdir dir)
    (hey/path/join dir (string "zsh-" (os/getpid) ".log"))))

(defn- sent
  ``What the stubs logged for `hey.FN ARGS`, as one trimmed string.``
  [fn & args]
  (spit stub-log "")
  (hey/with-envvars ["PATH" (string stubs ":" (os/getenv "PATH"))
                     "HEY_TEST_WM_LOG" stub-log]
    ($? zsh -c ,autoload-hey "hey-test" ,fn ,;args))
  (string/trim (slurp stub-log)))

(deftest hey.toast
  # jq keeps insertion order, so the whole payload is fair game here.
  (test (sent "hey.toast" "warn" "hi")
        `noctalia msg osd-show {"icon":"alert-triangle","value":"hi"}`)
  (test (sent "hey.toast" "-i" "moon" "-p" "0.5" "-m" "info" "x")
        `noctalia msg osd-show {"icon":"moon","value":"x","progress":0.5,"inactive":true}`))

(deftest hey.notify
  (test (sent "hey.notify" "error" "Title" "Body")
        "notify-send -a hey -u critical -- Title Body")
  (test (sent "hey.notify" "-a" "App" "-i" "/tmp/x.png" "info" "T")
        "notify-send -a App -u normal -i /tmp/x.png -- T")
  # A box with notify-send but no shell to show it: nothing, not a hang.
  (def bare (hey/path/join (hey/path :runtime "test.d") (string "zsh-" (os/getpid) ".bin")))
  (os/mkdir bare)
  (os/symlink (hey/path/find "zsh") (hey/path/join bare "zsh"))
  (os/symlink (hey/path/join stubs "notify-send") (hey/path/join bare "notify-send"))
  (test (hey/with-envvars ["PATH" bare "HEY_TEST_WM_LOG" stub-log]
          (zsh $? hey.notify info x > [stderr :null]))
        false))

(deftest hey.memcap
  (test (sent "hey.memcap" "50%" "chdman" "-i" "a b.iso")
        "systemd-run --user --scope --quiet --collect -p MemoryMax=50% -p MemorySwapMax=0 -- chdman -i a b.iso"))

(deftest hey.ask
  # -o asks once: a variable that's set is an answer, even one set to nothing.
  (test (zsh $<_ eval `unset x; hey.ask -o x P 2>/dev/null <<<yes; print -r -- "[$x]"`) "[yes]")
  (test (zsh $<_ eval `x=; hey.ask -o x P 2>/dev/null <<<yes; print -r -- "[$x]"`) "[]")
  # Without it, and with -s wherever it likes, it asks.
  (test (zsh $<_ eval `x=; hey.ask x P -s 2>/dev/null <<<yes; print -r -- "[$x]"`) "[yes]")
  (hey/with-envvars ["HEYDRYRUN" "1"]
    (test (zsh $<_ eval `hey.ask x P 2>/dev/null <<<yes; print -r -- "[${x-unset}]"`) "[unset]")))

(deftest hey.fetch
  (def dir (hey/path/join (hey/path :runtime "test.d") (string "zsh-" (os/getpid) ".fetch")))
  (os/mkdir dir)
  (defn fetch [script] (zsh $<_ eval ,(string "cd " dir "; exec 2>/dev/null; " script)))
  # By date: a copy no older than the server's is kept, a newer one replaces it.
  (test (fetch `echo one >src; hey.fetch dst file://$PWD/src; cat dst`) "one")
  (test (fetch `echo two >src; touch -d 2020-01-01 src; hey.fetch dst file://$PWD/src; cat dst`) "one")
  (test (fetch `echo three >src; touch -d '+1 hour' src; hey.fetch dst file://$PWD/src; cat dst`) "three")
  # A failure costs me neither the copy I had nor a .part left lying about.
  (test (fetch `hey.fetch dst file://$PWD/nope; print $? $(<dst) *.part(N)`) "1 three")
  # -m, by age: good for that long whatever the server has, then fetched again.
  (test (fetch `echo a >src; hey.fetch -m 15 m file://$PWD/src; echo b >src; hey.fetch -m 15 m file://$PWD/src; cat m`) "a")
  (test (fetch `touch -d '-20 min' m; hey.fetch -m 15 m file://$PWD/src; cat m`) "b"))

(deftest hey.do
  (test (zsh $<_ hey.do echo 10) "10")

  # -! keeps its own options, and COMMAND's words survive --run's re-parse.
  (test (zsh $<_ eval `cached-nix-shell() print -r -- $*; hey.do -! --keep FOO -p bar echo 'a b'`)
        `--keep FOO -p bar --run echo a\ b`)

  # A dry run says what it would do on stderr and does nothing on stdout.
  (hey/with-envvars ["HEYDRYRUN" "1"]
    (def err @"")
    (test (zsh $< hey.do echo 10 > [stderr err]) "")
    (test (empty? err) false)))
