(define-module (roquix packages rust-sources)
  #:use-module (guix packages)
  #:use-module ((guix licenses)
                #:prefix license:)
  #:use-module (guix download)
  #:use-module (guix git-download)
  #:use-module (guix gexp)
  #:use-module (guix build-system cargo)
  #:use-module (gnu packages rust))

(define (workspace-source repo commit hash)
  (origin
    (method git-fetch)
    (uri (git-reference (url (string-append "https://github.com/" repo))
                        (commit commit)))
    (file-name (git-file-name (basename repo) commit))
    (sha256 (base32 hash))))

;; Rune includes unpublished path dependencies and nested workspace roots.
(define-public opencode-rune-workspace
  (workspace-source "anomalyco/rune" "c3f2192701ae3cf9d4649afc9582b50ff900167d"
                    "1rj3rmq73zfl54y0pg7gxi4bph15h5f3bnlq9kwi08k1ji11d0r3"))

(define (workspace-crates repo commit version hash members licenses)
  (hidden-package
   (package
     (name (string-append "rust-" (basename repo) "-workspace"))
     (version (git-version version "0" commit))
     (source (workspace-source repo commit hash))
     (build-system cargo-build-system)
     (arguments
      (list #:skip-build? #t
            #:cargo-package-crates (list 'quote members)
            #:cargo-package-flags
            ''("--no-metadata" "--no-verify" "--exclude-lockfile")))
     (home-page (string-append "https://github.com/" repo))
     (synopsis (string-append "Pinned Cargo workspace members from " (basename repo)))
     (description "This package provides source crates from the upstream workspace.")
     (license licenses))))

(define-public rust-mlua-rune-workspace
  (workspace-crates "mlua-rs/mlua" "a0ad4535fc72ba89967a931c5be57b162b5f0f3f"
                    "0.12.2" "0l3k4bk7bn0ciqc8pywm8i74a0q7gl37yz13qk07x1n3sgkfr6ap"
                    '("mlua-sys" "mlua") license:expat))

(define-public rust-yrs-rune-workspace
  (workspace-crates "openooxml/y-crdt" "e785c00611ebce79ece115defa25295982cac165"
                    "0.27.3" "0ffiklsc2i98v3bzhcys418jx2l97qsd9j2awm76iimpm0cmx273"
                    '("yrs") license:expat))

(define-public rust-betteroffice-rune-workspace
  (let ((base
         (workspace-crates
          "openooxml/betteroffice" "ed0a3cea5bd24119c4f2e144a978849177e06fcd"
          "0.5.1" "0wj5ga4cs7v48s18imhj2drgbwzgkyd8fjik6ksnaaccs3w6bhkr"
          '("betteroffice-base-latin"
            "betteroffice-docx-edit"
            "betteroffice-docx-layout"
            "betteroffice-docx-parse"
            "betteroffice-docx-raster"
            "betteroffice-drawingml"
            "betteroffice-fonts"
            "betteroffice-fonts-intl"
            "betteroffice-fonts-latin"
            "betteroffice-metafile"
            "betteroffice-ooxml-diff"
            "betteroffice-ooxml-raster"
            "betteroffice-ooxml-text"
            "betteroffice-opc"
            "betteroffice-pptx"
            "betteroffice-pptx-edit"
            "betteroffice-pptx-parse"
            "betteroffice-pptx-raster"
            "betteroffice-pptx-render"
            "betteroffice-xlsx"
            "betteroffice-xlsx-calc"
            "betteroffice-xlsx-model"
            "betteroffice-xlsx-ops"
            "betteroffice-xlsx-parse"
            "betteroffice-xlsx-raster"
            "betteroffice-xlsx-render")
          (list license:asl2.0 license:silofl1.1))))
    (hidden-package
     (package
       (inherit base)
       (arguments
        (cons* #:phases
               #~(modify-phases %standard-phases
                   (add-before 'package 'stage-font-packs
                     (lambda _
                       (for-each
                        (lambda (pack)
                          (copy-recursively
                           (string-append "packages/" pack "/assets")
                           (string-append "crates/betteroffice-" pack "/assets")))
                        '("fonts-latin" "fonts-intl")))))
               (package-arguments base)))))))

(define-public rust-h3-workspace-0.0.8.e07e694
  (let ((commit "e07e69412876f7e26f026bd75a48b2704d8c8283"))
    (hidden-package
     (package
       (name "rust-h3-workspace")
       (version (git-version "0.0.8" "0" commit))
       (source
        (origin
          (method git-fetch)
          (uri (git-reference
                (url "https://github.com/hyperium/h3")
                (commit commit)))
          (file-name (git-file-name name version))
          (sha256
           (base32 "1kgh4vqwbg9xq1xs9y1fw7r9a04w60jgzhnlnsd8hxzrr00380by"))))
       (build-system cargo-build-system)
       (arguments
        (list #:skip-build? #t
              #:install-source? #t
              #:cargo-package-crates
              ''("h3" "h3-quinn" "h3-datagram")
              #:cargo-package-flags
              ''("--no-metadata" "--no-verify" "--exclude-lockfile")))
       (home-page "https://github.com/hyperium/h3")
       (synopsis "Pinned h3 workspace crates")
       (description
        "This package provides the h3 workspace members used by Codex as
versioned Cargo crates from its pinned upstream Git revision.")
       (license license:expat)))))

(define-public rust-sdks-source-modules
  '((guix build utils)
    (ice-9 ftw)))

(define rust-sdks-workspace-footer
  (string-append
   "\n[workspace]\n"
   "resolver = \"2\"\n"
   "\n[workspace.package]\n"
   "edition = \"2021\"\n"
   "repository = \"https://github.com/livekit/rust-sdks\"\n"
   "license = \"Apache-2.0\"\n"
   "\n[workspace.dependencies]\n"
   "imgproc = \"0.3.18\"\n"
   "libwebrtc = \"0.3.26\"\n"
   "livekit = \"0.7.33\"\n"
   "livekit-api = \"0.4.15\"\n"
   "livekit-ffi = \"0.12.49\"\n"
   "livekit-protocol = \"0.7.1\"\n"
   "livekit-runtime = \"0.4.0\"\n"
   "soxr-sys = \"0.1.2\"\n"
   "webrtc-sys = \"0.3.24\"\n"
   "webrtc-sys-build = \"0.3.13\"\n"
   "yuv-sys = \"0.3.13\"\n"
   "\n"
   "anyhow = \"1.0\"\n"
   "bytes = \"1.10\"\n"
   "clap = \"4.5\"\n"
   "console-subscriber = \"0.1\"\n"
   "env_logger = \"0.11\"\n"
   "futures = \"0.3\"\n"
   "futures-util = { version = \"0.3\", default-features = false }\n"
   "lazy_static = \"1.4\"\n"
   "log = \"0.4\"\n"
   "parking_lot = \"0.12\"\n"
   "prost = \"0.14\"\n"
   "prost-build = \"0.14\"\n"
   "prost-types = \"0.14\"\n"
   "rand = \"0.9\"\n"
   "serde = \"1\"\n"
   "serde_json = \"1.0\"\n"
   "thiserror = \"1\"\n"
   "tokio = { version = \"1\", default-features = false }\n"
   "\n"
   "eframe = { version = \"0.33.3\", default-features = false }\n"
   "egui = \"0.33.3\"\n"
   "egui-wgpu = \"0.33.3\"\n"
   "image = \"0.25\"\n"
   "wgpu = \"28.0\"\n"
   "winit = \"0.30.12\"\n"))

;; rust-sdks is a Cargo workspace, but keep its generated origins as per-crate
;; sources instead of a hidden workspace package using #:cargo-package-crates.
;; Cargo 0.94+ leaves target/package/tmp-crate/*.crate as scratch output from
;; `cargo package`; Guix master still scans target/package recursively, so that
;; workspace packaging path can fail until guix/guix#6825 reaches master from
;; rust-team.  This snippet extracts one crate and appends the workspace metadata
;; it needs, avoiding the broken repackaging path.
(define-public (rust-sdks-crate-snippet crate-dir)
  #~(begin
       (define crate-dir #$crate-dir)
       (define workspace-footer #$rust-sdks-workspace-footer)
       (copy-recursively crate-dir "crate-src")
       (for-each delete-file-recursively
                 (scandir "."
                          (lambda (name)
                            (not (member name
                                         '("." ".." "crate-src"))))))
       (copy-recursively "crate-src" ".")
       (delete-file-recursively "crate-src")
       (chmod "Cargo.toml" #o644)
       (let ((port (open-file "Cargo.toml" "a")))
         (display workspace-footer port)
         (close-port port))))

(define-public rust-agent-client-protocol-2.0.0.c97a520
  (let ((commit "c97a5203d3392f7f231514d84eea014f9f43e6fb"))
    (hidden-package
     (package
       (name "rust-agent-client-protocol")
       (version (git-version "2.0.0" "0" commit))
       (source
        (origin
          (method git-fetch)
          (uri (git-reference
                (url "https://github.com/agentclientprotocol/rust-sdk")
                (commit commit)))
          (file-name (git-file-name name version))
          (sha256
           (base32 "1m2w1g8x6y48zjk7z0qjy66v34wcmlxql9i9lhkpziy8fbjmqq7b"))))
       (build-system cargo-build-system)
       (arguments
        (list #:skip-build? #t
              #:install-source? #t
              #:cargo-package-crates
              ''("agent-client-protocol-derive"
                 "agent-client-protocol"
                 "agent-client-protocol-http")
              #:cargo-package-flags
              ''("--no-metadata" "--no-verify" "--exclude-lockfile")))
       (inputs
        (cargo-inputs
         'rust-agent-client-protocol-2.0.0.c97a520
         #:module '(roquix packages rust-crates)))
       (home-page "https://github.com/agentclientprotocol/rust-sdk")
       (synopsis "Rust implementation of the Agent Client Protocol")
       (description
        "This package provides the Rust Agent Client Protocol workspace as
versioned Cargo crates for other Guix Rust packages.")
       (license license:asl2.0)))))

(define-public rust-rmcp-workspace-3.6.0.b11a40d
  (let ((commit "b11a40d889e022087d7f2b8cd23aa28e19ceaf5b"))
    (hidden-package
     (package
       (name "rust-rmcp-workspace")
       (version (git-version "3.6.0" "0" commit))
       (source
        (origin
          (method git-fetch)
          (uri (git-reference
                (url "https://github.com/modelcontextprotocol/rust-sdk")
                (commit commit)))
          (file-name (git-file-name name version))
          (sha256
           (base32 "012j4hyxshc436fl37l6p3bp576x5lx9w7qlj98hx8vvg809vrfa"))))
       (build-system cargo-build-system)
       (arguments
        (list #:skip-build? #t
              #:install-source? #t
              ;; Package the macro crate first so rmcp's workspace dependency
              ;; resolves to the same pinned SDK revision in the vendor directory.
              #:cargo-package-crates ''("rmcp-macros" "rmcp")
              #:cargo-package-flags
              ''("--no-metadata" "--no-verify" "--exclude-lockfile")))
       (home-page "https://github.com/modelcontextprotocol/rust-sdk")
       (synopsis "Pinned Rust Model Context Protocol SDK crates")
       (description
        "This package provides the MCP SDK workspace members used by Codex as
versioned Cargo crates from its pinned upstream Git revision.")
       (license license:asl2.0)))))

(define-public rust-runfiles-0.1.0.b56cbaa
  (let ((commit "b56cbaa8465e74127f1ea216f813cd377295ad81")
        (revision "0"))
    (hidden-package
     (package
       (name "rust-runfiles")
       (version (git-version "0.1.0" revision commit))
       (source
        (origin
          (method git-fetch)
          (uri (git-reference
                (url "https://github.com/dzbarsky/rules_rust")
                (commit commit)))
          (file-name (git-file-name name version))
          (sha256
           (base32 "1sdmgr8gramp4z1kfsmbx083gpinzk8bz3vi0fchbwr1qhnmb6mq"))
          (modules '((guix build utils)))
          (snippet #~(begin
                       (mkdir-p "src")
                       (copy-file "rust/runfiles/runfiles.rs" "src/lib.rs")
                       (delete-file-recursively "rust")
                       (call-with-output-file "Cargo.toml"
                         (lambda (port)
                           (display
                            (string-append
                             "[package]\n"
                             "name = \"runfiles\"\n"
                             "version = \"0.1.0\"\n"
                             "authors = [\"Matt Sztolik <[email protected]>\"]\n"
                             "description = \"Runfiles lookup library for Bazel-built Rust binaries and tests.\"\n"
                             "repository = \"https://https://github.com/matts1/rust_runfiles\"\n"
                             "license = \"Apache-2.0\"\n"
                             "readme = \"README.md\"\n"
                             "edition = \"2021\"\n")
                            port)))))))
       (build-system cargo-build-system)
       (arguments
        (list #:skip-build? #t
              #:cargo-package-crates
              ''("runfiles")))
       (home-page "https://github.com/matts1/rust_runfiles")
       (synopsis "Runfiles lookup library for Bazel-built Rust binaries and tests.")
       (description "Runfiles lookup library for Bazel-built Rust binaries and tests.")
       (license license:asl2.0)))))

(define-public rust-sqlx-workspace-0.9.0.10462fa
  (let ((commit "10462fa4414c6c7f1ed1d39bb31678e3b726878c"))
    (hidden-package
     (package
       (name "rust-sqlx-workspace")
       (version (git-version "0.9.0" "0" commit))
       (source
        (origin
          (method git-fetch)
          (uri (git-reference
                (url "https://github.com/transact-rs/sqlx")
                (commit commit)))
          (file-name (git-file-name name version))
          (sha256
           (base32 "0s5daq5fna6ngz1jin36h9q7l87sxwqryfw55pyn5gms9iyx9fwh"))))
       (build-system cargo-build-system)
       (arguments
        (list #:skip-build? #t
              #:install-source? #t
              ;; Keep SQLite support and core traits on the same pinned revision.
              #:cargo-package-crates ''("sqlx-core" "sqlx-sqlite")
              #:cargo-package-flags
              ''("--no-metadata" "--no-verify" "--exclude-lockfile")))
       (home-page "https://github.com/transact-rs/sqlx")
       (synopsis "Pinned SQLx core and SQLite crates")
       (description
        "This package provides the SQLx workspace members used by Codex as
versioned Cargo crates from its pinned upstream Git revision.")
       (license (list license:expat license:asl2.0))))))

(define-public rust-rolldown-workspace-b9c75dd
  (origin
    (method url-fetch)
    (uri
     "https://codeload.github.com/rolldown/rolldown/tar.gz/b9c75ddc8bd50f2c1a4c7be0b548bdab5cba85ab")
    (file-name "vite-plus-rolldown.tar.gz")
    (sha256 (base32 "0jdm73y3fpzfy5c6f1mm76c82p4wwd07vmy998ci003dz1ik1c23"))))

(define-public rust-vite-task-workspace-6a23096
  (origin
    (method url-fetch)
    (uri
     "https://codeload.github.com/voidzero-dev/vite-task/tar.gz/6a23096aa2f04eb59225c6467b15c2965ee6ae33")
    (file-name "vite-task.tar.gz")
    (sha256 (base32 "1s8yjpa5kci6al522934as775401521y82sml78jxybch1adpfdz"))))

(define-public rust-oxc-node-workspace-16c0f34
  (origin
    (method url-fetch)
    (uri
     "https://codeload.github.com/oxc-project/oxc-node/tar.gz/16c0f340aebd927b72d941b693e51dd6f5264f17")
    (file-name "oxc-node.tar.gz")
    (sha256 (base32 "1m8xl33ikamq3jvpag2pz3vzgpg6n9rsg9g149wl58bpamiik3vn"))))

(define (voicevox-workspace name repo version commit hash members license)
  (hidden-package
   (package
     (name name)
     (version (git-version version "0" commit))
     (source
      (origin
        (method url-fetch)
        (uri (string-append "https://codeload.github.com/" repo "/tar.gz/" commit))
        (file-name (string-append name "-" commit ".tar.gz"))
        (sha256 (base32 hash))))
     (build-system cargo-build-system)
     (arguments
      (list #:rust rust-1.96
            #:skip-build? #t
            #:install-source? #t
            #:cargo-package-crates (list 'quote members)
            #:cargo-package-flags ''("--no-metadata" "--no-verify" "--exclude-lockfile")))
     (home-page (string-append "https://github.com/" repo))
     (synopsis "Pinned Rust workspace sources for VOICEVOX CORE")
     (description "This source package supplies the workspace members selected
by the VOICEVOX CORE lock file.")
     (license license))))

(define-public rust-open-jtalk-workspace-7c87b42
  (voicevox-workspace
   "rust-open-jtalk-workspace" "VOICEVOX/open_jtalk-rs" "0.1.25"
   "7c87b4227bb005b439a3ad473b48ce8975829576"
   "09d2daskiwk7wpm4mpf4ib7nmvqrcn49gpgzkpp0knq2s8k5ybh2"
   '("open_jtalk-sys" "open_jtalk") license:bsd-3))

(define-public rust-ort-workspace-9441708
  (voicevox-workspace
   "rust-ort-workspace" "pykeio/ort" "2.0.0-rc.12"
   "94417081c47f47f5a7d6a92ce94bb38fda10019f"
   "1f2357bcpm4nyk7xwj6fp66llp2vzq87sifkbsdzsln32w4hb16h"
   '("ort-sys" "ort") (list license:expat license:asl2.0)))
