(define-module (roquix packages opencode-rune)
  #:use-module (gnu packages assembly)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages commencement)
  #:use-module (gnu packages fontutils)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages python)
  #:use-module (gnu packages vulkan)
  #:use-module (gnu packages xdisorg)
  #:use-module (gnu packages xorg)
  #:use-module (guix build-system cargo)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module (roquix packages opencode)
  #:use-module (roquix packages wasm)
  #:use-module (roquix packages ghostty-vt))

(define %commit "dcdf4820354306bb00a5d1963fc6f4ee2b5c15ac")
(define %version "0.0.0-dev-503")

(define rune-source
  (origin
    (method git-fetch)
    (uri (git-reference (url "https://github.com/anomalyco/opencode-rune")
                        (commit %commit)))
    (file-name (git-file-name "opencode-rune" %version))
    (sha256 (base32 "1zmkj82xnrf0gkhiywbp5kmwcih0sbaqbcrw73ifxxp25hmgrsgd"))))

(define-public opencode-rune
  (package
    (name "opencode-rune")
    (version %version)
    (source rune-source)
    (build-system cargo-build-system)
    (supported-systems '("x86_64-linux" "aarch64-linux"))
    (arguments
     (list
      #:install-source? #f
      #:cargo-install-paths ''("apps/desktop")
      #:cargo-build-flags ''("--release" "--locked")
      #:cargo-test-flags ''("--release" "--locked" "--package" "opencode-desktop")
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'configure 'configure-desktop
            (lambda _
              ;; Keep the workspace settings and lockfile alongside Guix's
              ;; source replacement.  Both build and install use release-quick's
              ;; optimization settings through Cargo's standard release profile.
              (invoke "sh" "-c" "cat .cargo/config >> .cargo/config.toml")
              (delete-file ".cargo/config")
              (copy-file #$(file-append rune-source "/Cargo.lock") "Cargo.lock")
              (make-file-writable "Cargo.lock")
              (setenv "CARGO_PROFILE_RELEASE_LTO" "false")
              (setenv "CARGO_PROFILE_RELEASE_CODEGEN_UNITS" "16")
              (unsetenv "LIBSQLITE3_SYS_USE_PKG_CONFIG")
              (unsetenv "ZSTD_SYS_USE_PKG_CONFIG")
              (setenv "GHOSTTY_VT_LIB" #$(file-append opencode-rune-ghostty-vt "/lib/libghostty-vt.a"))
              (copy-recursively
               #$(car (cargo-inputs 'opencode-rune-workspace
                                   #:module '(roquix packages rust-crates)))
               "../rune" #:log (%make-void-port "w"))
              (let ((wasm "../rune/crates/rune-highlights/vendor/highlights.wasm"))
                (delete-file wasm)
                (copy-file #$(file-append pierre-highlights-wasm "/share/highlights/highlights.wasm")
                           wasm))
              (invoke "python3"
                      #$(local-file (search-path %load-path "roquix/packages/opencode-rune/use-workspaces.py")))
              (setenv "OPENCODE_RUNE_BUILD_CHANNEL" "dev")
              (setenv "OPENCODE_RUNE_VERSION" #$version)
              (setenv "OPENCODE_RUNE_COMMIT" #$%commit)
              (substitute* "crates/opencode-platform/src/telemetry.rs"
                (("_ => true,") "_ => false,"))))
          (add-after 'install 'install-desktop
            (lambda* (#:key inputs tests? #:allow-other-keys)
              (define (install-as file target)
                (let ((destination (string-append #$output "/" target)))
                  (mkdir-p (dirname destination))
                  (copy-file file destination)))
              (let ((bin (string-append #$output "/bin")))
                (rename-file (string-append bin "/opencode-desktop")
                             (string-append bin "/opencode-rune"))
                (wrap-program (string-append bin "/opencode-rune")
                  '("LD_LIBRARY_PATH" ":" prefix
                    #$(map (lambda (package) (file-append package "/lib"))
                           (list vulkan-loader libxkbcommon libx11 libxcb
                                 libxcursor libxi wayland fontconfig))))
                (when tests?
                  (invoke (string-append bin "/opencode-rune") "--list-scenes")))
              (install-as "apps/desktop/assets/icon/icon-1024.png"
                          "share/icons/hicolor/1024x1024/apps/opencode-rune.png")
              (install-as #$(local-file (search-path %load-path
                                          "roquix/packages/opencode-rune/opencode-rune.desktop"))
                          "share/applications/opencode-rune.desktop")
              (when (assoc-ref inputs "opencode")
                (let ((cli (string-append #$output "/share/opencode-rune/opencode-cli")))
                  (mkdir-p (dirname cli))
                  (call-with-output-file cli
                    (lambda (port)
                      (format port "#!~a~%export OPENCODE_DISABLE_MODELS_FETCH=\"${OPENCODE_DISABLE_MODELS_FETCH:-1}\"~%exec ~a \"$@\"~%"
                              (search-input-file inputs "/bin/sh")
                              (search-input-file inputs "/bin/opencode"))))
                  (chmod cli #o555)))
              (install-file "THIRD_PARTY_NOTICES.md"
                            (string-append #$output "/share/doc/opencode-rune")))))))
    ;; Luau uses std::log2, which this channel's GCC 14 libstdc++ exposes.
    (native-inputs (list python gcc-toolchain-14
                         cmake-minimal nasm pkg-config))
    (inputs (append (list bash-minimal alsa-lib dbus eudev fontconfig libxkbcommon
                          libx11 libxcb libxcursor libxi wayland vulkan-loader)
                    (if (string=? (%current-system) "x86_64-linux")
                        (list opencode)
                        '())
                    (cargo-inputs 'opencode-rune
                                  #:module '(roquix packages rust-crates))))
    (home-page "https://github.com/anomalyco/opencode-rune")
    (synopsis "Native desktop client for OpenCode")
    (description "OpenCode Rune provides a GPU-rendered desktop interface for
coding sessions, terminal tabs, and reviewing changes.")
    (license license:expat)))
