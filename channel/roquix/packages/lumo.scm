(define-module (roquix packages lumo)
  #:use-module (roquix build-system node)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages debian)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages gtk)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages nss)
  #:use-module (gnu packages node)
  #:use-module (gnu packages perl)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages tls)
  #:use-module (gnu packages web)
  #:use-module (gnu packages webkit)
  #:use-module (gnu packages xorg)
  #:use-module (gnu packages rust-crates)
  #:use-module (guix build-system cargo)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages))

(define tauri-cli
  (package
    (name "tauri-cli")
    (version "2.12.5")
    (source (crate-source "tauri-cli" version
                          "0mbwx5p67lc3vn2rnhqs4ivy7vsmcf2553gspnx4h0f00da1j056"))
    (build-system cargo-build-system)
    (arguments (list #:install-source? #f))
    (native-inputs (list pkg-config perl))
    (inputs (cons* openssl `(,zstd "lib")
                   (cargo-inputs 'tauri-cli #:module '(roquix packages rust-crates))))
    (home-page "https://tauri.app")
    (synopsis "Build and bundle Tauri applications")
    (description "The Tauri CLI builds desktop applications and packages their
executables, resources, icons and launchers for distribution.")
    (license (list license:asl2.0 license:expat))))

(define-public lumo-desktop
  (package
    (name "lumo-desktop")
    (version "0.5.12")
    (source (origin
              (method git-fetch)
              (uri (git-reference
                    (url "https://github.com/ProtonLumo/lumo-desktop")
                    (commit "54d374ad3db80d844e22fe67ba352b788728ac31")))
              (file-name (git-file-name name version))
              (sha256
               (base32 "18m0mdldwmjlfb7w783p5x6p1328z314i28v2wd0676sg3pacs26"))))
    (build-system cargo-build-system)
    (arguments
     (list
      #:install-source? #f
      #:cargo-test-flags ''("--features" "test-utils")
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'install-node-inputs #$node-inputs-phase)
          (add-after 'install-node-inputs 'prepare-webview
            (lambda _
              (symlink #$(file-append node-esbuild "/lib/node_modules/esbuild")
                       "node_modules/esbuild")
              (mkdir-p "node_modules/.bin")
              (symlink #$(file-append tauri-cli "/bin/cargo-tauri")
                       "node_modules/.bin/tauri")
              (chdir "src-tauri")))
          (add-before 'configure 'use-profile-command-path
            (lambda _
              ;; Desktop sessions can inherit Guix profiles without a login shell.
              (substitute* "src/tools/command_path.rs"
                (("candidates.retain" original)
                 (string-append
                  "candidates.splice(0..0, search_dirs_from_path("
                  "&std::env::var(\"PATH\").unwrap_or_default()));\n        " original)))))
          (replace 'build
            (lambda _
              ;; Upstream defaults to the development service.
              (setenv "LUMO_URL" "https://lumo.proton.me")
              (setenv "CARGO_NET_OFFLINE" "true")
              (setenv "CARGO_BUILD_JOBS" (number->string (parallel-job-count)))
              (with-directory-excursion ".."
                (invoke "npm" "run" "build" "--" "--bundles" "deb" "--ci"))))
          (add-before 'check 'prepare-tests
            (lambda _
              (setenv "CARGO_PROFILE_TEST_DEBUG" "0")
              (setenv "SSL_CERT_DIR" #$(file-append nss-certs "/etc/ssl/certs"))))
          (replace 'install
            (lambda _
              (apply (lambda (deb) (invoke "dpkg-deb" "--extract" deb "bundle"))
                     (find-files "target/release/bundle/deb" "\\.deb$"))
              (copy-recursively "bundle/usr" #$output)
              ;; The tray uses dlopen, so the linker omits this runtime path.
              (invoke "patchelf" "--add-rpath" #$(file-append libappindicator "/lib")
                      (string-append #$output "/bin/lumo-desktop")))))))
    (native-inputs (modify-inputs (node-inputs 'lumo #:omit-dev? #t)
                     (prepend cmake-minimal dpkg node patchelf perl pkg-config procps)))
    (inputs (cons* dbus gtk+ libappindicator libx11 openssl webkitgtk-for-gtk3
                   (cargo-inputs 'lumo-desktop #:module '(roquix packages rust-crates))))
    (home-page "https://proton.me/lumo")
    (synopsis "Desktop client for Proton Lumo")
    (description "Lumo connects Proton's AI assistant to desktop files and
tools through a Tauri web view with per-tool approvals.")
    (license license:gpl3)))
