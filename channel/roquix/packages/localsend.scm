(define-module (roquix packages localsend)
  #:use-module (guix build-system cargo)
  #:use-module (guix git-download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages gtk)
  #:use-module (gnu packages gnome)
  #:use-module (gnu packages perl)
  #:use-module (gnu packages pkg-config)
  #:use-module (roquix build-system dart)
  #:use-module (roquix build-system flutter))

(define localsend-version "1.19.1")

(define localsend-source
  (origin
    (method git-fetch)
    (uri (git-reference
          (url "https://github.com/localsend/localsend")
          (commit (string-append "v" localsend-version))))
    (file-name (git-file-name "localsend" localsend-version))
    (sha256 (base32 "0bpjl8hry06l951b21bz0dmqd2q42s5h5badq5sdm09b1mysv3m3"))))

;; The Rust networking library is built separately with the cargo build
;; system, so that the Flutter build does not need to fetch a Rust
;; toolchain through Cargokit while compiling the desktop application.
(define-public localsend-rust-lib
  (package
    (name "localsend-rust-lib")
    (version localsend-version)
    (source localsend-source)
    (build-system cargo-build-system)
    (arguments
     (list
      #:install-source? #f
      #:tests? #f
      #:cargo-build-flags
      ''("--release" "--package" "rust_lib_localsend_app" "--lib")
      #:phases
      #~(modify-phases %standard-phases
          (replace 'install
            (lambda _
              (install-file "target/release/librust_lib_localsend_app.so"
                            (string-append #$output "/lib"))
              (install-file "LICENSE"
                            (string-append #$output "/share/doc/" #$name
                                           "-" #$version)))))))
    (native-inputs (list pkg-config perl))
    (inputs (cargo-inputs 'rust_lib_localsend_app
                          #:module '(roquix packages rust-crates)))
    (home-page "https://localsend.org/")
    (synopsis "Rust networking library for LocalSend")
    (description
     "This package builds LocalSend's Rust networking library, which
implements device discovery and encrypted file transfer for the LocalSend
desktop application.")
    (license license:asl2.0)))

(define %desktop-file
  (local-file (canonicalize-path
               (search-path %load-path "roquix/packages/localsend/localsend.desktop"))))

(define-public localsend
  (package
    (name "localsend")
    (version localsend-version)
    (source localsend-source)
    (build-system flutter-build-system)
    (supported-systems '("x86_64-linux"))
    (arguments
     (list
      #:build-directory "app"
      #:executable "localsend_app"
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'patch-sources
            (lambda _
              ;; The autostart desktop entry is created at run time from
              ;; the executable path.  Use the installed command name so
              ;; that it also works through profile symlinks.
              (substitute* "app/lib/util/native/autostart_helper.dart"
                (("Exec=\\$\\{Platform\\.resolvedExecutable\\}")
                 "Exec=localsend_app"))
              ;; GCC reports a sign comparison in tray_manager 0.5.3
              ;; (which upstream builds with clang), so downgrade it
              ;; like the deprecated Ayatana declarations upstream
              ;; already tolerates for this plugin.
              (substitute* "app/linux/CMakeLists.txt"
                (("-Wno-error=deprecated-declarations")
                 "-Wno-error=deprecated-declarations -Wno-error=sign-compare"))
              ;; Build the Rust FFI plugin from the separately built
              ;; cargo package instead of invoking Cargokit (and Rustup
              ;; downloads) from the Flutter CMake build.
              (substitute* (string-append
                            "packages/localsend_isolates/rust_builder/"
                            "linux/CMakeLists.txt")
                (("include\\(\"\\.\\./cargokit/cmake/cargokit\\.cmake\"\\)\n")
                 "")
                (("apply_cargokit\\(.*\\)\n")
                 "")
                (("\"\\$\\{\\$\\{PROJECT_NAME\\}_cargokit_lib\\}\"")
                 (string-append "\"" #$localsend-rust-lib
                                "/lib/librust_lib_localsend_app.so\"")))))

          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (with-directory-excursion "app/build/linux/x64/release/bundle/lib"
                  (for-each (lambda (file)
                              (unless (file-exists? file)
                                (error "missing LocalSend library" file)))
                            '("librust_lib_localsend_app.so"
                              "libtray_manager_plugin.so"))))))
          (add-after 'install 'install-extras
            (lambda* (#:key outputs #:allow-other-keys)
              (define out (assoc-ref outputs "out"))
              (define lib-dir (string-append out "/lib/localsend"))
              ;; The jni plugin is only built when a JDK is present.
              ;; It is not used on Linux desktop and would otherwise
              ;; require libjvm at load time.
              (when (file-exists?
                     (string-append lib-dir "/lib/libdartjni.so"))
                (delete-file (string-append lib-dir "/lib/libdartjni.so")))
              (for-each
               (lambda (size)
                 (let ((dir (string-append out "/share/icons/hicolor/"
                                           size "x" size "/apps")))
                   (mkdir-p dir)
                   (copy-file (string-append "app/assets/img/logo-" size ".png")
                              (string-append dir "/localsend.png"))))
               '("32" "128" "256" "512"))
              (let ((desktop (string-append
                              out "/share/applications/"
                              "org.localsend.localsend_app.desktop")))
                (mkdir-p (dirname desktop))
                (copy-file #$%desktop-file desktop)
                (substitute* desktop (("@out@") out))
                (invoke "desktop-file-validate" desktop)))))))
    (native-inputs
     (cons (list "desktop-file-utils" desktop-file-utils)
           (pub-inputs 'localsend)))
    (inputs (list libappindicator libdbusmenu))
    (home-page "https://localsend.org/")
    (synopsis "Open source cross-platform alternative to AirDrop")
    (description
     "LocalSend is a free and open-source app that allows you to securely
share files and messages with nearby devices over your local network
without needing an internet connection.  It uses a REST API and HTTPS
encryption, and does not require a third-party server.")
    (license license:asl2.0)))
