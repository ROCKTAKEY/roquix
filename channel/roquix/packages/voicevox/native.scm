(define-module (roquix packages voicevox native)
  #:use-module (gnu packages build-tools)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages python)
  #:use-module (gnu packages rust)
  #:use-module (guix build-system cargo)
  #:use-module (guix build-system pyproject)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages))

(define* (native-extension name version repository tag hash crate library file
                           #:key configure)
  (hidden-package
   (package
     (name name)
     (version version)
     (source
      (origin
        (method git-fetch)
        (uri (git-reference (url repository) (commit tag)))
        (file-name (git-file-name name version))
        (sha256 (base32 hash))))
     (build-system cargo-build-system)
     (inputs (cargo-inputs (string->symbol name)
                           #:module '(roquix packages rust-crates)))
     (native-inputs (list cmake-minimal python))
     (arguments
      (list
       #:rust rust-1.96
       #:install-source? #f
       #:cargo-build-flags (list 'quote (list "--locked" "--release" "-p" crate))
       #:phases
       #~(modify-phases %standard-phases
           (add-before 'configure 'preserve-lockfile
             (lambda _
               (rename-file "Cargo.lock" "upstream.lock")))
           (add-after 'configure 'configure-extension
             (lambda _
               (rename-file "upstream.lock" "Cargo.lock")
               ;; Guix verifies each crate origin and supplies checksum stubs.
               (substitute* "Cargo.lock" (("^checksum = .*") ""))
               (setenv "CC" "gcc")
               (setenv "CXX" "g++")
               #$(or configure #~#t)))
           (replace 'check
             (lambda _
               (invoke "readelf" "-h" (string-append "target/release/" #$library))))
           (replace 'install
             (lambda _
               (mkdir-p (string-append #$output "/lib"))
               (copy-file (string-append "target/release/" #$library)
                          (string-append #$output "/lib/" #$file)))))))
     (home-page repository)
     (synopsis "Native extension for VOICEVOX")
     (description "Native extension built for the dependency version used by VOICEVOX.")
     (license license:expat))))

(define-public voicevox-rolldown
  (native-extension
   "voicevox-rolldown" "1.0.1"
   "https://github.com/rolldown/rolldown" "v1.0.1"
   "1h2rb3iqmm9r0f1cykqnjgypckm1a5akz1s2a6xm4ndrrs3zqvnq"
   "rolldown_binding" "librolldown_binding.so" "rolldown-binding.linux-x64-gnu.node"
   #:configure #~(begin (setenv "RUSTFLAGS" "--cfg tokio_unstable")
                        (setenv "WORKSPACE_DIR" (getcwd)))))

(define-public voicevox-oxc-parser
  (native-extension
   "voicevox-oxc-parser" "0.127.0"
   "https://github.com/oxc-project/oxc" "crates_v0.127.0"
   "0wxg3wnyk3l1m1y0bscygyj6pqhf0ahbna2c7w9790rzf461cm6l"
   "oxc_parser_napi" "liboxc_parser_napi.so" "parser.linux-x64-gnu.node"))

(define-public voicevox-oxc-resolver
  (native-extension
   "voicevox-oxc-resolver" "11.19.1"
   "https://github.com/oxc-project/oxc-resolver" "v11.19.1"
   "0f83yp67969dwhczzvx1c5blq0d052hy6vbldibpqd7981wa63qp"
   "oxc_resolver_napi" "liboxc_resolver_napi.so" "resolver.linux-x64-gnu.node"))

(define-public voicevox-kanalizer
  (hidden-package
   (package
     (name "python-kanalizer")
     (version "0.1.1")
     (source
      (origin
        (method url-fetch)
        (uri (pypi-uri "kanalizer" version))
        (sha256 (base32 "11jacxhapg7ynppzb7sggzdfsmlkrzwj4ni0y11xq7rd6cx55r3i"))))
     (build-system pyproject-build-system)
     (native-inputs (list maturin rust-1.96 (list rust-1.96 "cargo")))
     (inputs (cargo-inputs 'voicevox-kanalizer #:module '(roquix packages rust-crates)))
     (arguments
      (list
       #:configure-flags #~'(("build-args" . "--locked --offline"))
       #:imported-modules (append %cargo-build-system-modules %pyproject-build-system-modules)
       #:modules '(((guix build cargo-build-system) #:prefix cargo:)
                   (guix build pyproject-build-system)
                   (guix build utils))
       #:phases
       #~(modify-phases %standard-phases
           (add-after 'unpack 'prepare-cargo
             (lambda args
               (rename-file "Cargo.lock" "upstream.lock")
               (for-each (lambda (phase)
                           (apply (assoc-ref cargo:%standard-phases phase) args))
                         '(prepare-rust-crates unpack-rust-crates configure
                           patch-cargo-checksums))
               (rename-file "upstream.lock" "Cargo.lock")
               (substitute* "Cargo.lock" (("^checksum = .*") ""))
               (mkdir-p "crates/kanalizer-rs/models")
               (copy-file
                #$(origin
                    (method url-fetch)
                    (uri (string-append "https://huggingface.co/VOICEVOX/kanalizer-model/"
                                        "resolve/v5/model/c2k.safetensors"))
                    (sha256 (base32 "04q5i72iwjrvnmlc3vdsxbsp9y7i1ma7hzpdv0rlrx8d1ff6xa5h")))
                "crates/kanalizer-rs/models/model-c2k.safetensors")))
           (replace 'check
             (lambda _
               (invoke "python" "-c" "import kanalizer; assert kanalizer.convert('test')"))))))
     (home-page "https://github.com/VOICEVOX/kanalizer")
     (synopsis "Convert English words to Japanese kana")
     (description "Kanalizer predicts the kana pronunciation of English words.")
     (license license:expat))))
