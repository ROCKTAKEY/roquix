(define-module (roquix packages omher)
  #:use-module (roquix build-system node)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages curl)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages gtk)
  #:use-module (gnu packages node)
  #:use-module (gnu packages nss)
  #:use-module (gnu packages perl)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages ssh)
  #:use-module (gnu packages tls)
  #:use-module (gnu packages webkit)
  #:use-module (guix build-system cargo)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module (gnu packages rust-crates)
  #:use-module ((roquix packages pnpm) #:select (pnpm-10))
  #:autoload (roquix packages hermes) (hermes)
  #:use-module ((roquix packages hermes interpreter) #:select (hermes-python)))

(define omher-source
  (origin
    (method git-fetch)
    (uri (git-reference
          (url "https://github.com/rlaope/oh-my-hermes")
          (commit "3c157a751c123af3a456d828107a6a05be967969")))
    (file-name (git-file-name "omher" "1.2.8"))
    (sha256 (base32 "10f4w7q857ymc4d6x08kia4wvxjp4j1hf84i1463hnl8ycqs80vd"))))

(define-public omher
  (package
    (name "omher")
    (version "1.2.8")
    (source omher-source)
    (build-system cargo-build-system)
    (supported-systems '("x86_64-linux"))
    (arguments
     (list #:install-source? #f
           ;; Process fixtures create and execute temporary SSH and PTY helpers.
           #:parallel-tests? #f
           #:cargo-build-flags ''("--release" "--features" "tauri/custom-protocol" "--bin" "omher")
           #:cargo-test-flags ''("--release" "--features" "tauri/custom-protocol" "--tests")
           #:phases
           #~(modify-phases %standard-phases
               (add-after 'unpack 'install-node-inputs #$node-inputs-phase)
               (add-after 'install-node-inputs 'build-frontend
                 (lambda _
                   (chdir "apps/omher")
                   (invoke "node" "node_modules/typescript/bin/tsc" "-b")
                   (invoke "node" "node_modules/vite/bin/vite.js" "build")
                   (chdir "src-tauri")
                   ;; Local subprocesses and PTY test fixtures need Guix executables.
                   (substitute* (append (find-files "src" "\\.rs$") (find-files "tests" "\\.rs$"))
                     (("/bin/sh") #$(file-append bash-minimal "/bin/sh")))
                   (substitute* '("src/cli.rs" "src/daemon.rs")
                     (("/bin/cat") (which "cat")))
                   (substitute* '("src/program_resume.rs" "src/ports.rs")
                     (("/bin/sleep") (which "sleep")))
                   (substitute* "src/ports.rs"
                     (("/usr/bin/awk") (which "awk"))
                     (("/usr/bin/python3") #$(file-append hermes-python "/bin/python3")))
                   (substitute* "src/sessions.rs"
                     (("/usr/bin/touch") (which "touch")))
                   (substitute* '("src/program_resume.rs" "src/conv_move.rs")
                     (("/usr/bin:/bin") (getenv "PATH")))
                   (substitute* "src/conv_move.rs"
                     (("/usr/bin/true") (which "true"))
                     (("/bin/rm") (which "rm")))
                   ;; Release-mode tests use the source tree and a loopback HTTP feed.
                   (substitute* "src/bridge.rs"
                     (("cfg!\\(debug_assertions\\)") "cfg!(any(test, debug_assertions))"))
                   (substitute* "src/updates_rig.rs"
                     (("\"endpoints\":") "\"dangerousInsecureTransportProtocol\": true, \"endpoints\":"))
                   (substitute* "src/sessions.rs"
                     (("OsString::from\\(\"/usr/bin:/bin\"\\)")
                      (string-append "OsString::from(\"" #$coreutils "/bin\")"))
                     (("[{][}]:/usr/bin:/bin") (string-append "{}:" #$coreutils "/bin"))
                     (("/bin/cat") (which "cat"))
                     (("/usr/bin/yes") (which "yes"))
                     (("/bin/bash") #$(file-append bash-minimal "/bin/bash")))
                   (substitute* "src/peers.rs"
                     (("/usr/bin:/bin") (getenv "PATH")))
                   ;; Tauri's Linux resource resolver assumes an FHS install prefix.
                   (substitute* "src/lib.rs"
                     (("app.path\\(\\).resource_dir\\(\\).ok\\(\\)")
                      (string-append "Some(std::path::PathBuf::from(\"" #$output "/lib/omher\"))")))))
               (add-before 'check 'set-test-certificates
                 (lambda _
                   (setenv "SSL_CERT_FILE"
                           #$(file-append nss-certs-for-test
                                          "/etc/ssl/certs/ca-certificates.crt"))))
               (replace 'install
                 (lambda _
                   (let ((bin (string-append #$output "/bin/omher"))
                         (exe (string-append #$output "/libexec/omher")))
                     (install-file "target/release/omher" (dirname exe))
                     ;; The GTK tray loads libappindicator with dlopen.
                     (invoke "patchelf" "--add-rpath" #$(file-append libappindicator "/lib") exe)
                     (mkdir-p (dirname bin))
                     ;; Omher normally finds Hermes's Python under the user's Hermes home.
                     ;; Guix installs Python and the Hermes modules in separate store
                     ;; locations, so the desktop launcher supplies both paths.
                     (call-with-output-file bin
                       (lambda (port)
                         (format port "#!~a~%" #$(file-append bash-minimal "/bin/sh"))
                         (display "if test -z \"$OMHER_HERMES_PYTHON\"; then\n" port)
                         (format port "  export OMHER_HERMES_PYTHON=~s~%"
                                 #$(file-append hermes-python "/bin/python3"))
                         (format port "  export OMHER_HERMES_ROOT=~s~%fi~%"
                                 #$(file-append hermes "/lib/hermes/source"))
                         (format port "export PATH=\"~a${PATH:+:$PATH}:~a\"~%"
                                 #$(file-append hermes "/bin")
                                 (string-join
                                  (list #$(file-append openssh "/bin")
                                        #$(file-append curl "/bin")
                                        #$(file-append coreutils "/bin")
                                        #$(file-append bash-minimal "/bin")) ":"))
                         (format port "exec ~s \"$@\"~%" exe)))
                     (chmod bin #o555))
                   ;; The Guix interpreter keeps Hermes libraries in the Hermes output.
                   ;; Activate them in the bridge process so other Python tools stay isolated.
                   (substitute* "../bridge/omher_bridge.py"
                     (("    ensure_hermes_on_path\\(root\\)" original)
                      (string-append original "\n"
                                     "    if os.environ.get('OMHER_HERMES_ROOT') == str(root):\n"
                                     "        import site\n"
                                     "        site.addsitedir(str(root.parent / 'site-packages'))"))
                     (("DEFAULT_HERMES_ROOT = _default_hermes_root\\(\\)")
                      "DEFAULT_HERMES_ROOT = Path(os.environ.get('OMHER_HERMES_ROOT') or _default_hermes_root())"))
                   (install-file "../bridge/omher_bridge.py" (string-append #$output "/lib/omher/bridge"))
                   (install-file "../THIRD_PARTY_NOTICES.md" (string-append #$output "/share/doc/omher"))
                   (install-file "icons/icon.png" (string-append #$output "/share/pixmaps/omher"))
                   (make-desktop-entry-file
                    (string-append #$output "/share/applications/omher.desktop")
                    #:name "omher" #:exec (string-append #$output "/bin/omher %U")
                    #:icon (string-append #$output "/share/pixmaps/omher/icon.png")
                    #:mime-type '("x-scheme-handler/omher")
                    #:categories '("Development")))))))
    (native-inputs
     (modify-inputs (node-inputs 'omher #:directory "apps/omher"
                                 #:manager #~(list #$(file-append pnpm-10 "/bin/pnpm"))
                                 #:install-flags #~'("--config.node-linker=hoisted"))
       (prepend curl node patchelf perl pkg-config)))
    (inputs (cons* hermes openssh gtk+ openssl webkitgtk-for-gtk3 libappindicator dbus
                   (cargo-inputs 'omher #:module '(roquix packages rust-crates))))
    (home-page "https://omher.app/")
    (synopsis "Desktop workspace for Hermes Agent")
    (description "Omher brings Hermes conversations, tasks and agent terminals
together in a Tauri desktop application.")
    (license license:expat)))
