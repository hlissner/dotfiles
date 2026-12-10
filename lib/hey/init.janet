(import spork/path :export true)
(import spork/json :export true)
(import sh :export true)
(import ./lib :export true :prefix "")
(import ./docs :export true :prefix "")
(import ./cmd :export true :prefix "")

# Janet lacks an analogue for 'trap X EXIT'; I emulate this with handle-exit,
# defer, and os/sigaction. However, this causes os/sleep to be uninterruptable.
# exit and abort live in ./lib, so that ./docs can reach them.
(def- *exit-handlers* @[])

(defmacro- with-handled-exits [& body]
  (defn- on-exit [type]
    (each [handler sig] *exit-handlers*
      (when (index-of sig [:exit type])
        (handler type)))
    (unless (= type :exit)
      (os/exit 1)))
  ~(defer (,on-exit :exit)
     (setdyn :exit-handled true)
     (os/sigaction :int (partial ,on-exit :int) true)
     (os/sigaction :term (partial ,on-exit :term) true)
     # os/exit evades all these signal handlers, as well as defer, so as long as
     # downstream promises to avoid os/exit (and use our exit instead), this
     # won't be an issue.
     (try (do ,;body)
          ([err fib]
           (if (= (first err) :exit)
             (do (,on-exit :exit)
                 (os/exit (in err 1)))
             (propagate err fib))))))

(defn trap [handler &opt sig]
  (array/push *exit-handlers* [handler sig]))

(defn- proc-id [pid]
  (when-let [stat (try (slurp (string "/proc/" pid "/stat")) ([_] nil))]
    # comm may hold spaces and parens, so count fields from the last ")".
    (string pid " " (get (string/split " " (last (string/split ")" stat))) 20))))

(defn- lock-held? [file]
  (when-let [id  (try (string/trim (slurp file)) ([_] nil))
             pid (scan-number (first (string/split " " id)))]
    (= id (proc-id pid))))

(defn- lock-acquire [file]
  (def me (proc-id (os/getpid)))
  (def tmp (string file "." (os/getpid)))
  (os/mkdir (path/dirname file))
  (spit tmp me)
  # A hard link either lands whole or not at all, so nobody ever reads a
  # half-written lock and mistakes it for an abandoned one.
  (defer (os/rm tmp)
    (while (not (try (do (os/link tmp file) true) ([_] false)))
      (if (lock-held? file)
        (os/sleep 0.25)
        # Its owner died without cleaning up (SIGKILL, or a signal landing
        # before the trap below was armed).
        (try (os/rm file) ([_] nil)))))
  me)

(defn- lock-release [file me]
  (when (= me (try (string (slurp file)) ([_] nil)))
    (os/rm file)))

(defmacro os/with-lock [file & body]
  (with-syms [$file $me]
    ~(let [,$file ,file
           _ (log 3 "Locking with %s" ,$file)
           ,$me (,lock-acquire ,$file)]
       (,trap (fn [&] (,lock-release ,$file ,$me)) :exit)
       ,;body)))

# Where a script's own arguments start, and my path walk stops.
(defn- flag? [arg]
  (peg/match (peg! '(+ (* "-" :w*) (* "--" :w*))) arg))

(defn- resolve-1 [kind base & args]
  (if (index-of (type base) [:array :tuple])
    # A nil entry is one fewer place to look, not an error, so a caller can
    # offer a directory it isn't sure of (config/$WM/bin on a tty) as-is.
    (some |(if $0 (resolve-1 kind $0 ;args)) base)
    (let [base (if (path/abspath? base) base (or (path/find base) base))]
      (case (os/stat base :mode)
        nil nil
        :file [base ;args]
        :directory
        (do (var depth 0)
            (var target nil)
            (var crumbs @[])
            (each arg args
              (cond
                (flag? arg) (break)
                (let [crumb (path/join (or target base) arg)
                      dir (path/sibling :directory crumb "" ".d")]
                  (++ depth)
                  (array/push crumbs crumb)
                  (if dir
                    (set target dir)
                    (do (if (= kind :directory) (-- depth))
                        (break))))))
            (if (= kind :directory)
              [target ;(slice args depth)]
              (do (each crumb (reverse crumbs)
                    (when-let [file (path/sibling :file crumb ;*script-exts* "")]
                      (set target file)
                      (break))
                    (-- depth))
                  (when target
                    [target ;(slice args depth)]))))
        (abort "Invalid file or directory: %s" base)))))

(defn resolve [base & args]
  (resolve-1 :file base ;args))

(defn resolve-dir [base & args]
  (resolve-1 :directory base ;args))

(defn- find-rule
  "Return the [pattern destination] pair in RULES that COMMAND matches, if any."
  [rules command args]
  (find (fn [[pat _]]
          (case (type pat)
            :function (pat command ;args)
            :keyword  (= pat (keyword command))
            :string   (= pat command)
            :tuple    (if (keyword? (first pat))
                        (index-of (keyword command) pat)
                        (peg/match pat command))
            (abort "Invalid rule pattern: %q" pat)))
        (rule-pairs rules)))

(defn- rule-fallback
  ``Return the destination RULES ends with when nothing matches, if it has one.
  A bare string fallback becomes an exec of that command plus the arguments.``
  [rules]
  (when (odd? (length rules))
    (let [fallback (last rules)]
      (if (string? fallback)
        {:exec |[fallback ;$&]}
        fallback))))

(defn- menu-abort
  "Complain that a subcommand was expected, then list RULES and exit 1."
  [file rules &opt builtins]
  (echo :error "Subcommand required.\n")
  (if file (help [file] *err*))
  (echo "\nCOMMANDS:")
  (echo (format-commands rules builtins))
  (exit 1))

(defn- eval-dispatcher
  "Build the op handler for a rule that resolves to Janet function F."
  [command f cargs]
  (unless (function? f)
    (abort "Invalid :eval destination for %s: %q" command f))
  (let [own (fn-file f)
        file (or own (dyn :script))]
    (fn [op]
      (case op
        :which (echo (string/join [file ;cargs] " "))
        :help  (help [file ;cargs])
        :dump  (print-specs own)
        :call  (f command ;cargs)))))

(defn- exec-dispatcher
  "Build the op handler for a rule that resolves to a script on disk."
  [command sargs]
  (let [pargs (unless (empty? sargs) (resolve ;sargs))
        base (first sargs)]
    (unless pargs
      (cond
        (nil? base)
        (abort "Unknown command: %q" command)

        (not (path/directory? base))
        (abort "%s: not found" (path/abbrev base))

        (one? (length sargs))
        (abort "%s: which script? %s has: %s" command (path/abbrev base)
               (string/join (sorted (map |(path/no-ext $0 ;*script-exts* ".d")
                                         (os/dir base)))
                            " "))

        (abort "%s: no such script in %s" (in sargs 1) (path/abbrev base))))
    (fn [op]
      (case op
        :which (echo (string/join pargs " "))
        :help  (help pargs)
        :dump  (print-specs (first pargs))
        :call  (let [code (os/execute pargs :p)]
                 (unless (zero? code) (exit code))
                 code)))))

(defn- rules-dispatcher
  ``Build the op handler for nested rulesets with no subcommand.``
  [file rules]
  (fn [op]
    # help and which are dispatch-1's, and don't work down here.
    (case op
      :which (echo (or file (dyn :script)))
      :help  (if file (help [file]) (echo (format-commands rules [])))
      :dump  (print-commands rules [])
      :call  (menu-abort file rules []))))

(defn- dispatcher-for
  ``Return an op handler for COMMAND per RULES, which can be:

    FN                  a command, called (FN COMMAND ;ARGS)
    STRING              a script, run with ARGS
    {:eval FN}          FN returns [COMMAND-FN ;ARGS] to call
    {:exec FN|STRING}   FN returns [SCRIPT ;ARGS] to run
    {:rules FN|RULES}   a nested ruleset, or a FN that returns one

  Every FN in a struct is called with (COMMAND ;ARGS). A struct may also carry
  :doc and, for a PEG pattern with no keyword to name it, :name.``
  [rules &opt command & args]
  (unless command (break))
  (let [pair (find-rule rules command args)
        dest (if pair (in pair 1) (rule-fallback rules))]
    (log 2 "dispatcher-for=%q" dest)
    (cond
      (function? dest) (eval-dispatcher command dest args)
      (string? dest)   (exec-dispatcher command [dest ;args])
      (nil? dest)      (abort "Unknown command: %q" command)
      (not (dictionary? dest)) (abort "Invalid rule destination: %q" dest)

      (dest :eval)
      (let [[f & cargs] ((dest :eval) command ;args)]
        (eval-dispatcher command f cargs))

      (dest :exec)
      (let [x (dest :exec)]
        (exec-dispatcher command (if (string? x) [x ;args] (x command ;args))))

      (dest :rules)
      (let [r (dest :rules)
            rules (if (function? r) (r command ;args) r)]
        (if (empty? args)
          (rules-dispatcher (fn-file r) rules)
          (dispatcher-for rules ;args)))

      (abort "Invalid rule destination: %q" dest))))

# Set once by dispatch-1, read everywhere. Also exported as HEYSCRIPT,
# HEYDRYRUN and HEYDEBUG, for the shell scripts downstream of me.
(defdyn *script* "The script hey dispatched to.")
(defdyn *dryrun* "Whether to print commands instead of running them.")
(defdyn *debug* "Verbosity, 0-3. See the -? flags.")

# The flags hey eats before a subcommand ever sees them.
(def- *global-flags* ["-?" "-??" "-???" "-!" "-h" "--help"])

(defn dryrun? []
  (dyn :dryrun (not (empty? (or (os/getenv "HEYDRYRUN") "")))))

(defn debug? [&opt n]
  (<= (or n 1) (debug-level)))

(defmacro do?
  "A wrapper for janet-sh macros to no-op them if DRYRUN is active."
  [& args]
  ~(if (,dryrun?)
     (,(first args)
       echo "DRYRUN:"
       ,;(map |(cond (index-of (string $0) ["|" ">" ">>" "<" "^"]) (string $0)
                     (keyword? $0) (describe $0)
                     $0)
              (slice args 1)))
     (,;args)))

(def- ssh-reached @{})

(defn ssh-to
  ``ssh's arguments for HOST, to splice in where a bare host would go: every
  command after the first rides the one connection, kept under my runtime dir
  until a minute past its last use, and rsync is told to do the same. A
  handheld that nods off between two handshakes is how I learned a dozen of
  them per script is a dozen chances to fail, each blamed on whatever the
  command happened to be for. So the handshake happens here, thrice if it
  must, and it's ssh that gets to say why not. Just HOST under dry-run.``
  [host]
  (if (dryrun?)
    [host]
    (let [dir (path :runtime "ssh")
          opts ["-o" "ControlMaster=auto" "-o" (string "ControlPath=" dir "/%C") "-o" "ControlPersist=60"]
          err @""]
      (unless (ssh-reached host)
        (sh/$? mkdir -p -m 700 ,dir)
        (os/setenv "RSYNC_RSH" (string/join ["ssh" ;opts] " "))
        (unless (some (fn [_] (buffer/clear err)
                        (sh/$? ssh -n ,;opts -o ConnectTimeout=10 ,host true > [stderr err]))
                      (range 3))
          (abort "Can't reach %s over ssh: %s" host (string/trim err)))
        (put ssh-reached host true))
      [;opts host])))

(defn- dispatch-1 [file rules & args]
  (let [idx (index-of "--" args -1)
        largs (slice args 0 idx)
        rargs (if (= idx -1) [] (slice args idx -1))
        help? (or (index-of "-h" largs)
                  (index-of "--help" largs))]
    (setdyn :script (script-path file))
    (setdyn :dryrun (or (index-of "-!" largs) (dryrun?)))
    (setdyn :debug
       (cond (index-of "-???" largs) 3
             (index-of "-??" largs) 2
             (index-of "-?" largs) 1
             (dyn :debug (scan-number (or (os/getenv "HEYDEBUG") "")))))
    # For downstream shell scripts
    (os/setenv "HEYSCRIPT" (dyn :script))
    (os/setenv "HEYDRYRUN" (if (dyn :dryrun) "1"))
    (os/setenv "HEYDEBUG"  (if (dyn :debug) (string (dyn :debug))))
    (with-handled-exits
      (if (debug?)  (log "Enabled debug mode (level=%d)" (dyn :debug)))
      (if (dryrun?) (log "Enabled dry run mode"))
      # For child processes that may not have its environment available (like
      # system units or cronjobs).
      (with-envvars ["PATH" (string/join (exec-path) ":")
                     "DOTFILES_HOME" (path :home)]
        (let [args [;(filter |(not (index-of $0 *global-flags*)) largs)
                    ;rargs]
              op (case* (first args)
                   ["h" "help"] :help
                    "which" :which
                    :call)]
          (cond
            (and (= op :help) (= (get args 1) "--scan"))
            (print-scan ;(slice args 2))

            (and (= op :help) (= (get args 1) "--dump"))
            (if-let [command (get args 2)
                     cmd (dispatcher-for rules ;(slice args 2))]
              (cmd :dump)
              (print-commands rules))

            (if-let [cmd (dispatcher-for rules ;(slice args (if (= op :call) 0 1)))]
              (cmd (if help? :help op))
              (menu-abort (dyn :script) rules))))))))

(defmacro dispatch [rules & args]
  ~(,dispatch-1 ,(dyn :current-file) [,;rules] ;args))

# Resolved on $PATH instead of absolute path b/c hey is compiled ahead of time
# now (see modules/hey.nix).
(def- *hey-bin* "hey")

# These three expand to sh/$?, which resolves wherever they are *used*, not here
# -- so the namespaced spelling is the one that has to travel, and it does, via
# the re-export above. Callers needs only `(use hey)`.
(defmacro hey [& args]
  ~(do (def output @"")
       (def errout @"")  # naming this `error` would shadow the function
       (cond ,(tuple 'sh/$? *hey-bin* ;args
                      '> '(unquote output)
                      '> '[stderr errout])
             (do (when (debug?)
                   (log "stderr: %s" errout))
                 (,string/chomp output))
             (string/has-prefix? "error: " errout)
             (error (,string/no-prefix "error: " (,string/chomp errout)))
             (do (echo :err (,string/chomp errout))
                 (,exit 16)))))

(defmacro hey! [& args]
  (tuple 'do? 'sh/$? *hey-bin* ;args))

(defmacro hey? [& args]
  ~(do (def output @"")
       (def errout @"")
       (if ,(tuple 'sh/$? *hey-bin* ;args
                   '> '(unquote output)
                   '> '[stderr errout])
         (do (when (debug?)
               (log "stderr: %s" errout))
             (,string/chomp output)))))

(defmacro hey* [& args]
  ~(when-let [out (hey ,;args)]
     (string/split "\n" out)))
