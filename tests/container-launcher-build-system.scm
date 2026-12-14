(use-modules (roquix build container-launcher)
             (roquix build-system container-launcher)
             (guix build utils)
             ((guix build syscalls) #:select (mkdtemp!))
             (guix build-system)
             (guix packages)
             (guix gexp)
             (guix profiles)
             (gnu packages base)
             (rnrs io ports)
             (srfi srfi-1)
             (srfi srfi-64))

(test-begin "container-launcher-build-system")

(test-equal "wrapper package uses its own build system"
  'container-launcher
  (build-system-name container-launcher-build-system))

(let ((bag ((build-system-lower container-launcher-build-system)
            "hello-container"
            #:payload hello
            #:executable "hello"
            #:inputs '()
            #:native-inputs '()
            #:outputs '("out")
            #:system "x86_64-linux"
            #:target #f)))
  (test-equal "payload, profile, and launcher are pinned build inputs"
    '("payload" "runtime-profile" "launcher")
    (map car (bag-host-inputs bag))))

(let* ((bag ((build-system-lower container-launcher-build-system)
             "hello-container"
             #:payload hello
             #:executable "hello"
             #:inputs `(("coreutils" ,coreutils))
             #:native-inputs '()
             #:outputs '("out")
             #:system "x86_64-linux"
             #:target #f))
       (runtime-profile (cadr (assoc "runtime-profile" (bag-host-inputs bag)))))
  (test-equal "package inputs are available inside the container"
    '("hello" "coreutils")
    (map manifest-entry-name
         (manifest-entries (profile-content runtime-profile)))))

(let* ((environment-file (file-append hello "/bin/hello"))
       (bag ((build-system-lower container-launcher-build-system)
             "hello-container"
             #:payload hello
             #:executable "hello"
             #:set-environment (list (cons "APP_FILE" environment-file))
             #:inputs '()
             #:native-inputs '()
             #:outputs '("out")
             #:system "x86_64-linux"
             #:target #f))
       (launcher (cadr (assoc "launcher" (bag-host-inputs bag)))))
  (test-assert "environment files are pinned as launcher dependencies"
    (any (lambda (input)
           (eq? (gexp-input-thing input) environment-file))
         ((@@ (guix gexp) gexp-inputs) (program-file-gexp launcher)))))

(test-error "environment values must be strings or Guix file references" #t
  ((build-system-lower container-launcher-build-system)
   "hello-container"
   #:payload hello
   #:executable "hello"
   #:set-environment '(("APP_FILE" . 42))
   #:inputs '()
   #:native-inputs '()
   #:outputs '("out")
   #:system "x86_64-linux"
   #:target #f))

(test-error "container options must be booleans" #t
  ((build-system-lower container-launcher-build-system)
   "hello-container"
   #:payload hello
   #:executable "hello"
   #:network? 'yes
   #:inputs '()
   #:native-inputs '()
   #:outputs '("out")
   #:system "x86_64-linux"
   #:target #f))

(test-error "microphone forwarding requires private audio" #t
  ((build-system-lower container-launcher-build-system)
   "hello-container"
   #:payload hello #:executable "hello" #:desktop-application "hello"
   #:desktop-microphone? #t
   #:inputs '() #:native-inputs '() #:outputs '("out")
   #:system "x86_64-linux" #:target #f))

;; The host rewrites the shortcut to invoke flatpak run with the app ID.
;; This package installs the application as a Guix launcher.
(test-error "DynamicLauncher cannot install a shortcut for a Guix payload" #t
  ((build-system-lower container-launcher-build-system)
   "hello-container"
   #:payload hello #:executable "hello" #:desktop-application "hello"
   #:desktop-portals '(DynamicLauncher)
   #:inputs '() #:native-inputs '() #:outputs '("out")
   #:system "x86_64-linux" #:target #f))

(test-error "portal access requires a desktop application identity" #t
  ((build-system-lower container-launcher-build-system)
   "hello-container"
   #:payload hello #:executable "hello" #:desktop-portals '(FileChooser)
   #:inputs '() #:native-inputs '() #:outputs '("out")
   #:system "x86_64-linux" #:target #f))

(test-error "desktop temporary storage must have an absolute base" #t
  ((build-system-lower container-launcher-build-system)
   "hello-container"
   #:payload hello #:executable "hello"
   #:desktop-application "hello"
   #:desktop-temporary-directory "relative"
   #:inputs '() #:native-inputs '() #:outputs '("out")
   #:system "x86_64-linux" #:target #f))

(test-equal "explicit environment and mounts become separate arguments"
  '("shell" "-q" "--pure" "-C" "--manifest=/store/manifest.scm" "--no-cwd"
    "-N" "-F" "-E" "^DISPLAY$" "-E" "APP_MODE=compact"
    "--share=/tmp/host path=/inside path"
    "--expose=/run/user/1000=/run/user/1000"
    "--" "app" "file with spaces")
  (container-command-arguments
   "/store/manifest.scm" "app"
   #:preserve-environment '("DISPLAY")
   #:set-environment '(("APP_MODE" . "compact"))
   #:share '(("/tmp/host path" . "/inside path"))
   #:expose '(((environment "XDG_RUNTIME_DIR")
               . "/run/user/1000"))
   #:network? #t
   #:emulate-fhs? #t
   #:arguments '("file with spaces")
   #:getenv (lambda (name)
              (and (string=? name "XDG_RUNTIME_DIR") "/run/user/1000"))))

(test-equal "missing optional environment mount is omitted"
  '("shell" "-q" "--pure" "-C" "--manifest=/store/manifest.scm" "--no-cwd"
    "--" "app")
  (container-command-arguments
   "/store/manifest.scm" "app"
   #:share '((environment "XDG_RUNTIME_DIR"))
   #:getenv (lambda (_) #f)))

(test-equal "desktop launcher and actions use the wrapper"
  '("Exec=/store/wrapper/bin/app --open %U"
    "TryExec=/store/wrapper/bin/app"
    "DBusActivatable=false"
    "Icon=app"
    "MimeType=text/plain;")
  (map (lambda (line)
         (rewrite-desktop-line line "/store/wrapper/bin/app"))
       '("Exec=/old/app --open %U"
         "TryExec=/old/app"
         "DBusActivatable=true"
         "Icon=app"
         "MimeType=text/plain;")))

(test-error "desktop entries with env prefixes need explicit handling" #t
  (rewrite-desktop-line "Exec=env MODE=compact /old/app" "/store/wrapper/bin/app"))

(let* ((root (mkdtemp! "/tmp/roquix-container-launcher-XXXXXX"))
       (payload (string-append root "/payload"))
       (output (string-append root "/output"))
       (applications (string-append payload "/share/applications"))
       (desktop-file (string-append applications "/app.desktop"))
       (nested-applications (string-append applications "/vendor"))
       (nested-desktop (string-append nested-applications "/other.desktop"))
       (installed-desktop
        (string-append output "/share/applications/app.desktop")))
  (mkdir-p applications)
  (mkdir-p nested-applications)
  (mkdir-p (string-append payload "/share/icons"))
  (call-with-output-file desktop-file
    (lambda (port)
      (display "[Desktop Entry]\nExec=/old/app %U\n" port)
      (display "[Desktop Action NewWindow]\nExec=/old/app --new\n" port)
      (display "Icon=app\n" port)))
  (call-with-output-file nested-desktop
    (lambda (port)
      (display "[Desktop Entry]\nExec=/old/app --other\n" port)))
  (install-desktop-metadata payload output "app")
  (test-equal "installed desktop actions retain arguments and use the wrapper"
    (string-append "[Desktop Entry]\nExec=" output "/bin/app %U\n"
                   "[Desktop Action NewWindow]\nExec=" output
                   "/bin/app --new\nIcon=app\n")
    (call-with-input-file installed-desktop get-string-all))
  (test-assert "icon directory stays visible in the wrapper package"
    (string=? (readlink (string-append output "/share/icons"))
              (string-append payload "/share/icons")))
  (test-equal "nested desktop file keeps its desktop ID path"
    (string-append "[Desktop Entry]\nExec=" output "/bin/app --other\n")
    (call-with-input-file
        (string-append output "/share/applications/vendor/other.desktop")
      get-string-all))
  (delete-file-recursively root))

(let* ((root (mkdtemp! "/tmp/roquix-container-dbus-XXXXXX"))
       (payload (string-append root "/payload"))
       (output (string-append root "/output"))
       (applications (string-append payload "/share/applications")))
  (mkdir-p applications)
  (call-with-output-file (string-append applications "/app.desktop")
    (lambda (port)
      (display "[Desktop Entry]\nType=Application\nDBusActivatable=true\n" port)
      (display "[Desktop Action NewWindow]\nExec=/old/app --new\n" port)))
  (install-desktop-metadata payload output "app")
  (test-equal "D-Bus-only desktop entry gains a main launcher Exec"
    (string-append "[Desktop Entry]\nType=Application\n"
                   "DBusActivatable=false\nExec=" output "/bin/app\n"
                   "[Desktop Action NewWindow]\nExec=" output
                   "/bin/app --new\n")
    (call-with-input-file
        (string-append output "/share/applications/app.desktop")
      get-string-all))
  (delete-file-recursively root))

(let ((runner (test-runner-current)))
  (test-end "container-launcher-build-system")
  (exit (if (zero? (test-runner-fail-count runner)) 0 1)))
