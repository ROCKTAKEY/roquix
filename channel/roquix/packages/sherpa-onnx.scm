(define-module (roquix packages sherpa-onnx)
  #:use-module (gnu packages machine-learning)
  #:use-module (guix build-system cmake)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (gcrypt base16))

(define (cmake-source name url hash)
  (list (string-append "source-" name)
        (origin (method url-fetch) (uri url) (file-name name)
                (sha256 (base16-string->bytevector hash)))))

(define-public sherpa-onnx
  (package
    (name "sherpa-onnx")
    (version "1.12.28")
    (source
     (origin (method url-fetch)
             (uri (string-append "https://codeload.github.com/k2-fsa/sherpa-onnx/tar.gz/refs/tags/v" version))
             (file-name (string-append name "-" version ".tar.gz"))
             (sha256 (base32 "16dqplsa8f2affdfvzqnb519yj8z1h23rw0s9pr17k2q2lmfpfwr"))))
    (build-system cmake-build-system)
    (arguments
     (list #:tests? #f
           #:configure-flags #~(list "-DBUILD_SHARED_LIBS=ON"
                                     "-DSHERPA_ONNX_ENABLE_PORTAUDIO=OFF"
                                     "-DSHERPA_ONNX_ENABLE_WEBSOCKET=OFF"
                                     "-DSHERPA_ONNX_ENABLE_BINARY=OFF"
                                     "-DSHERPA_ONNX_BUILD_C_API_EXAMPLES=OFF")
           #:phases
           #~(modify-phases %standard-phases
               (add-before 'configure 'use-local-sources
                 (lambda* (#:key inputs #:allow-other-keys)
                   (setenv "HOME" (getcwd))
                   (mkdir-p "Downloads")
                   (for-each
                    (lambda (input)
                      (when (string-prefix? "source-" (car input))
                        (symlink (cdr input)
                                 (string-append "Downloads/" (substring (car input) 7)))))
                    inputs)
                   (setenv "SHERPA_ONNXRUNTIME_INCLUDE_DIR"
                           (dirname (car (find-files #$(file-append onnxruntime "/include")
                                                     "^onnxruntime_c_api.h$"))))
                   (setenv "SHERPA_ONNXRUNTIME_LIB_DIR" #$(file-append onnxruntime "/lib")))))))
    (inputs (list onnxruntime))
    (native-inputs
     (list
      (cmake-source "kaldi-native-fbank-1.22.3.tar.gz"
                    "https://github.com/csukuangfj/kaldi-native-fbank/archive/refs/tags/v1.22.3.tar.gz"
                    "9176cc66fc7ce1edf85cf355b06e320c57db6297df74277f575183468893cf61")
      (cmake-source "kaldi-decoder-0.2.11.tar.gz"
                    "https://github.com/k2-fsa/kaldi-decoder/archive/refs/tags/v0.2.11.tar.gz"
                    "85ca462535592541eb5ba6d21843009cf34738f51b28b71f84882a3694b528bf")
      (cmake-source "kaldifst-1.7.17.tar.gz"
                    "https://github.com/k2-fsa/kaldifst/archive/refs/tags/v1.7.17.tar.gz"
                    "c4b701a23a400bda8032586b02c7e0d5e813a765832df60c23e6df9e62b010f4")
      (cmake-source "openfst-sherpa-onnx-2024-06-19.tar.gz"
                    "https://github.com/csukuangfj/openfst/archive/refs/tags/sherpa-onnx-2024-06-19.tar.gz"
                    "5c98e82cc509c5618502dde4860b8ea04d843850ed57e6d6b590b644b268853d")
      (cmake-source "simple-sentencepiece-0.7.tar.gz"
                    "https://github.com/pkufool/simple-sentencepiece/archive/refs/tags/v0.7.tar.gz"
                    "1748a822060a35baa9f6609f84efc8eb54dc0e74b9ece3d82367b7119fdc75af")
      (cmake-source "json-3.12.0.tar.gz"
                    "https://github.com/nlohmann/json/archive/refs/tags/v3.12.0.tar.gz"
                    "4b92eb0c06d10683f7447ce9406cb97cd4b453be18d7279320f7b2f025c10187")
      (cmake-source "espeak-ng-f6fed6c58b5e0998b8e68c6610125e2d07d595a7.zip"
                    "https://github.com/csukuangfj/espeak-ng/archive/f6fed6c58b5e0998b8e68c6610125e2d07d595a7.zip"
                    "70cbf4050e7a014aae19140b05e57249da4720f56128459fbe3a93beaf971ae6")
      (cmake-source "piper-phonemize-78a788e0b719013401572d70fef372e77bff8e43.zip"
                    "https://github.com/csukuangfj/piper-phonemize/archive/78a788e0b719013401572d70fef372e77bff8e43.zip"
                    "89641a46489a4898754643ce57bda9c9b54b4ca46485fdc02bf0dc84b866645d")
      (cmake-source "hclust-cpp-2026-02-25.tar.gz"
                    "https://github.com/csukuangfj/hclust-cpp/archive/refs/tags/2026-02-25.tar.gz"
                    "8f14e024c709d73afb40ae69cb22de4b73dba67cbce40f2e518813da8139ab56")
      (cmake-source "eigen-3.4.1.tar.gz"
                    "https://gitlab.com/libeigen/eigen/-/archive/3.4.1/eigen-3.4.1.tar.gz"
                    "b93c667d1b69265cdb4d9f30ec21f8facbbe8b307cf34c0b9942834c6d4fdbe2")
      (cmake-source "kissfft-febd4caeed32e33ad8b2e0bb5ea77542c40f18ec.zip"
                    "https://github.com/mborgerding/kissfft/archive/febd4caeed32e33ad8b2e0bb5ea77542c40f18ec.zip"
                    "497103e664168ebe39580b757adbe616f6cf85a16572af581ca7bc42d0ab13fd")))
    (home-page "https://github.com/k2-fsa/sherpa-onnx")
    (synopsis "Speech processing with ONNX Runtime")
    (description "Sherpa ONNX provides C and C++ APIs for speech recognition and synthesis.")
    ;; The TTS backend links eSpeak NG into the shared library.
    (license (list license:asl2.0 license:gpl3+))))
