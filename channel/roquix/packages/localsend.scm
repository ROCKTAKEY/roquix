(define-module (roquix packages localsend)
  #:use-module (guix build-system cargo)
  #:use-module (guix git-download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages fontutils)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages gl)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages gnome)
  #:use-module (gnu packages gtk)
  #:use-module (gnu packages build-tools)
  #:use-module (gnu packages perl)
  #:use-module (gnu packages pkg-config)
  #:use-module (roquix build-system dart)
  #:use-module (roquix packages localsend-pub))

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

(define desktop-drop-source
  (origin
    (method git-fetch)
    (uri (git-reference
          (url "https://github.com/MixinNetwork/flutter-plugins.git")
          (commit "5f33a92bf8d6da7ee3a26f9a7d675f984ace66f9")))
    (file-name (git-file-name "desktop_drop" "5f33a92"))
    (sha256 (base32 "1w9q5m5253kd2ai81k96xz37l1iv5bh3hdddqnxw96dcwkx57961"))))

(define device-apps-source
  (origin
    (method git-fetch)
    (uri (git-reference
          (url "https://github.com/Tienisto/device_apps.git")
          (commit "5dc7956d938541254d2e175766b3b84ea38bb85b")))
    (file-name (git-file-name "device_apps" "5dc7956"))
    (sha256 (base32 "0vrczjqmd7k3si3r80cjafbmy3639l6dln3qw26rvq11wq297dx2"))))

(define pasteboard-source
  (origin
    (method git-fetch)
    (uri (git-reference
          (url "https://github.com/Seidko/flutter-plugins.git")
          (commit "58748dae405df5e68a131e4905d48e75d0624be2")))
    (file-name (git-file-name "pasteboard" "58748da"))
    (sha256 (base32 "0xjjywwpqapfy06d0nf72d4l1qz25xi94j6maf1r4740jc8vi2zv"))))

(define permission-handler-windows-source
  (origin
    (method git-fetch)
    (uri (git-reference
          (url "https://github.com/localsend/permission_handler_windows_noop.git")
          (commit "2dadd8afbf81e0e3e4791d7144e689555e58f649")))
    (file-name (git-file-name "permission_handler_windows" "2dadd8a"))
    (sha256 (base32 "00w700nfc9q1xhl5diy8hisfcinqxfjiswd0bdkichd5xafzfczr"))))

(define-public localsend
  (package
    (name "localsend")
    (version localsend-version)
    (source localsend-source)
    (build-system dart-build-system)
    (supported-systems '("x86_64-linux"))
    (arguments
     (list
      #:build-directory "app"
      #:install-plan
      '(("app/build/linux/x64/release/bundle" "lib/localsend"))
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'patch-sources
            (lambda _
              ;; Use the locked Git sources without a mutable Git mirror.
              (call-with-output-file "app/pubspec_overrides.yaml"
                (lambda (port)
                  (display "dependency_overrides:\n" port)
                  (format port "  desktop_drop:~%    path: ~a/packages/desktop_drop~%"
                          #$desktop-drop-source)
                  (format port "  device_apps:~%    path: ~a~%"
                          #$device-apps-source)
                  (format port "  pasteboard:~%    path: ~a/packages/pasteboard~%"
                          #$pasteboard-source)
                  (format port "  permission_handler_windows:~%    path: ~a~%"
                          #$permission-handler-windows-source)))
              ;; The autostart desktop entry is created at run time from
              ;; the executable path.  Use the installed command name so
              ;; that it also works through profile symlinks.
              (substitute* "app/lib/util/native/autostart_helper.dart"
                (("Exec=\\$\\{Platform\\.resolvedExecutable\\}")
                 "Exec=localsend_app"))
              ;; Build the Rust FFI plugin from the separately built
              ;; cargo package instead of invoking Cargokit (and Rustup
              ;; downloads) from the Flutter CMake build.
              ;; GCC reports a sign comparison in tray_manager 0.5.3
              ;; (which upstream builds with clang), so downgrade it
              ;; like the deprecated Ayatana declarations upstream
              ;; already tolerates for this plugin.
              (substitute* "app/linux/CMakeLists.txt"
                (("-Wno-error=deprecated-declarations")
                 "-Wno-error=deprecated-declarations -Wno-error=sign-compare"))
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

          ;; The linker keeps the runner's $ORIGIN/lib entry but
          ;; does not add the GTK library directories it also
          ;; needs, and the plugins' build-tree RUNPATH does not
          ;; contain their own directory, where the bundled Flutter
          ;; library lives.  Fix both up here, before validation.
          (add-after 'strip 'fix-bundle-runpath
            (lambda* (#:key inputs outputs #:allow-other-keys)
              (define out (assoc-ref outputs "out"))
              (define (input-lib-directory file)
                (let ((path (search-input-file inputs file)))
                  (and path (dirname path))))
              (define bundle-runpath
                (string-join
                 ((@ (srfi srfi-1) filter-map)
                  input-lib-directory
                  '("/lib/libgtk-3.so.0" "/lib/libgdk-3.so.0"
                    "/lib/libpangocairo-1.0.so.0" "/lib/libpango-1.0.so.0"
                    "/lib/libharfbuzz.so.0" "/lib/libatk-1.0.so.0"
                    "/lib/libcairo-gobject.so.2" "/lib/libcairo.so.2"
                    "/lib/libgdk_pixbuf-2.0.so.0" "/lib/libgio-2.0.so.0"
                    "/lib/libgobject-2.0.so.0" "/lib/libglib-2.0.so.0"
                    "/lib/libz.so.1" "/lib/libepoxy.so.0"
                    "/lib/libfontconfig.so.1" "/lib/libstdc++.so.6"
                    "/lib/libgcc_s.so.1" "/lib/libappindicator3.so.1"
                    "/lib/libdbusmenu-glib.so.4"))
                 ":"))
              (invoke "patchelf" "--add-rpath" bundle-runpath
                      (string-append out "/lib/localsend/localsend_app"))
              (invoke "patchelf" "--add-rpath" bundle-runpath
                      (string-append out
                                     "/lib/localsend/lib/"
                                     "libflutter_linux_gtk.so"))
              (for-each
               (lambda (file)
                 (invoke "patchelf" "--set-rpath"
                         (string-append "$ORIGIN:" bundle-runpath)
                         file))
               (find-files (string-append out "/lib/localsend/lib")
                           "_plugin\\.so$"))))
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (let ((bundle "app/build/linux/x64/release/bundle"))
                  (for-each
                   (lambda (file)
                     (unless (file-exists? (string-append bundle "/" file))
                       (error "missing bundle file" file)))
                   '("localsend_app"
                     "lib/librust_lib_localsend_app.so"
                     "lib/libflutter_linux_gtk.so"
                     "lib/libapp.so"
                     "lib/libtray_manager_plugin.so"
                     "data/icudtl.dat"
                     "data/flutter_assets/AssetManifest.bin"))))))
          (add-after 'install 'install-extras
            (lambda* (#:key inputs outputs #:allow-other-keys)
              (define out (assoc-ref outputs "out"))
              (define lib-dir (string-append out "/lib/localsend"))
              ;; The jni plugin is only built when a JDK is present.
              ;; It is not used on Linux desktop and would otherwise
              ;; require libjvm at load time.
              (when (file-exists?
                     (string-append lib-dir "/lib/libdartjni.so"))
                (delete-file (string-append lib-dir "/lib/libdartjni.so")))
              (let ((bin (string-append out "/bin")))
                (mkdir-p bin)
                (call-with-output-file (string-append bin "/localsend_app")
                  (lambda (port)
                    (format port
                            (string-append
                             "#!~a/bin/bash~%"
                             "export LD_LIBRARY_PATH=~a/lib:~a/lib"
                             "${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}~%"
                             "export FONTCONFIG_FILE="
                             "${FONTCONFIG_FILE:-~a/etc/fonts/fonts.conf}~%"
                             "export XDG_DATA_DIRS="
                             "~a/share:${XDG_DATA_DIRS:-}~%"
                             "export PATH=~a/bin:${PATH}~%"
                             "exec ~a/localsend_app \"$@\"~%")
                            (assoc-ref inputs "bash-minimal")
                            lib-dir
                            (assoc-ref inputs "mesa")
                            (assoc-ref inputs "fontconfig-minimal")
                            (assoc-ref inputs "gsettings-desktop-schemas")
                            (assoc-ref inputs "xdg-utils")
                            lib-dir)))
                (chmod (string-append bin "/localsend_app") #o755))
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
                (call-with-output-file desktop
                  (lambda (port)
                    (format port
                            (string-append
                             "[Desktop Entry]~%"
                             "Type=Application~%"
                             "Name=LocalSend~%"
                              "GenericName=An open source cross-platform "
                              "alternative to AirDrop~%"
                              "Comment=Securely share files and messages "
                              "with nearby devices over your local network~%"
                             "Exec=~a/bin/localsend_app %U~%"
                             "Icon=localsend~%"
                             "Terminal=false~%"
                             "Categories=GTK;FileTransfer;Network;Utility;~%"
                             "Keywords=Sharing;LAN;Files;~%"
                             "StartupNotify=true~%"
                             "StartupWMClass=org.localsend.localsend_app~%")
                            out)))
                (invoke "desktop-file-validate" desktop)))))))
    (native-inputs
     (append (list (list "cmake-minimal" cmake-minimal)
                   (list "ninja" ninja)
                   (list "patchelf" patchelf)
                   (list "pkg-config" pkg-config)
                   (list "xz" xz)
                   (list "desktop-file-utils" desktop-file-utils))
             (pub-inputs localsend-pub-packages)))
    (inputs
     (list (list "bash-minimal" bash-minimal)
           (list "gcc:lib" gcc "lib")
           (list "glib" glib)
           (list "gtk+" gtk+)
           (list "libepoxy" libepoxy)
           (list "fontconfig-minimal" fontconfig)
           (list "mesa" mesa)
           (list "zlib" zlib)
           (list "libappindicator" libappindicator)
           (list "libdbusmenu" libdbusmenu)
           (list "xdg-utils" xdg-utils)
           (list "gsettings-desktop-schemas"
                 gsettings-desktop-schemas)))
    (home-page "https://localsend.org/")
    (synopsis "Open source cross-platform alternative to AirDrop")
    (description
     "LocalSend is a free and open-source app that allows you to securely
share files and messages with nearby devices over your local network
without needing an internet connection.  It uses a REST API and HTTPS
encryption, and does not require a third-party server.")
    (license license:asl2.0)))
