(define-module (roquix packages voicevox-core)
  #:use-module (gnu packages base)
  #:use-module (gnu packages cmake)
  #:use-module (guix build-system cargo)
  #:use-module (gnu packages rust)
  #:use-module (guix build-system copy)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module ((nonguix licenses) #:prefix nonfree:))

(define core-source
  (origin
    (method url-fetch)
    (uri "https://codeload.github.com/VOICEVOX/voicevox_core/tar.gz/refs/tags/0.17.0")
    (file-name "voicevox-core-0.17.0.tar.gz")
    (sha256 (base32 "1gpqbk1y3ksp5138lva4dgnadkw28rcw82awlbkx4gin189i498f"))))

(define-public voicevox-open-jtalk-source
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/VOICEVOX/open_jtalk/tar.gz/"
                        "d2a2cbfcbd69abc74993ed8bab3fabc0111c9727"))
    (file-name "open-jtalk-1.11.tar.gz")
    (sha256 (base32 "16lgcffplai8dg8bcz7xim357n1ga8am4sb8m94r8sra447szgil"))))

(define-public voicevox-core
  (package
    (name "voicevox-core")
    (version "0.17.0")
    (source core-source)
    (build-system cargo-build-system)
    (inputs (cargo-inputs 'voicevox-core #:module '(roquix packages rust-crates)))
    (native-inputs (list cmake-minimal))
    (arguments
     (list
      #:rust rust-1.96
      #:install-source? #f
      #:features ''("load-onnxruntime")
      #:cargo-build-flags ''("--locked" "--release" "-p" "voicevox_core_c_api")
      #:phases
      #~(modify-phases %standard-phases
          (add-before 'configure 'preserve-lockfile
            (lambda _
              (rename-file "Cargo.lock" "upstream.lock")))
          (add-after 'configure 'configure-core
            (lambda _
              (rename-file "upstream.lock" "Cargo.lock")
              ;; Guix supplies the Git snapshots as crates at the locked revisions.
              (substitute* "Cargo.toml"
                (("git = \"https://github.com/pykeio/ort.git\", rev = \"[^\"]+\"")
                 "version = \"=2.0.0-rc.12\"")
                (("^git = .*open_jtalk-rs.git\"") "version = \"=0.1.25\"")
                (("^git = .*process_path.git\"") "version = \"=0.1.4\"")
                (("^rev = .*") ""))
              (substitute* "Cargo.lock"
                (("^checksum = .*") "")
                (("^source = \"git\\+.*")
                 "source = \"registry+https://github.com/rust-lang/crates.io-index\"\n"))
              ;; CMake FetchContent normally clones open_jtalk's 1.11 branch.
              (mkdir "open-jtalk")
              (invoke "tar" "xf"
                      #$voicevox-open-jtalk-source
                      "-C" "open-jtalk" "--strip-components=1")
              (setenv "CMAKE_TOOLCHAIN_FILE" (string-append (getcwd) "/toolchain.cmake"))
              (call-with-output-file "toolchain.cmake"
                (lambda (port)
                  (format port
                          "set(FETCHCONTENT_SOURCE_DIR_OPENJTALK ~s CACHE PATH \"\")~%"
                          (string-append (getcwd) "/open-jtalk"))))
              (setenv "CMAKE_POLICY_VERSION_MINIMUM" "3.5")))
          (replace 'check
            (lambda _
              (invoke "nm" "-D" "--defined-only" "target/release/libvoicevox_core.so")))
          (replace 'install
            (lambda _
              (install-file "target/release/libvoicevox_core.so"
                            (string-append #$output "/lib")))))))
    (home-page "https://github.com/VOICEVOX/voicevox_core")
    (synopsis "VOICEVOX speech synthesis core library")
    (description "This library exposes the speech and singing inference interfaces
used by VOICEVOX Engine and loads an ONNX Runtime at run time.")
    (license license:expat)))

(define-public voicevox-onnxruntime
  (package
    (name "voicevox-onnxruntime")
    (version "1.23.2")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://github.com/VOICEVOX/onnxruntime-builder/"
                           "releases/download/voicevox_onnxruntime-" version
                           "/voicevox_onnxruntime-linux-x64-" version ".tgz"))
       (sha256 (base32 "1nrg46llfq0ljf0wqx2n5zrh3p5q5p517bjwz4din840baywyq08"))))
    (build-system copy-build-system)
    (supported-systems '("x86_64-linux"))
    (arguments
     (list #:install-plan
           ''(("lib" "lib")
              ("TERMS.txt" "share/doc/voicevox-onnxruntime/")
              ("third-party-notices.html" "share/doc/voicevox-onnxruntime/"))
           #:strip-binaries? #f
           #:validate-runpath? #f))
    (home-page "https://github.com/VOICEVOX/onnxruntime-builder")
    (synopsis "Inference runtime for official VOICEVOX voice models")
    (description "The official CPU runtime includes the proprietary reader for
the vv_bin format.  The upstream VOICEVOX ONNX Runtime terms apply.")
    (license (nonfree:nonfree
              "file://share/doc/voicevox-onnxruntime/TERMS.txt"))))
