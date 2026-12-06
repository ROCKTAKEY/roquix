(define-module (roquix packages voicevox native)
  #:use-module (gnu packages build-tools)
  #:use-module (gnu packages python)
  #:use-module (gnu packages rust)
  #:use-module (guix build-system cargo)
  #:use-module (guix build-system pyproject)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages))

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
