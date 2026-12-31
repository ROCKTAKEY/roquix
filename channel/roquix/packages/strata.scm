(define-module (roquix packages strata)
  #:use-module (guix build-system cmake)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages check)
  #:use-module (gnu packages llvm)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages nss)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages python)
  #:use-module (gnu packages python-compression)
  #:use-module (gnu packages python-web)
  #:use-module (gnu packages python-xyz)
  #:use-module (gnu packages rocm)
  #:use-module (gnu packages rocm-libs)
  #:use-module (gnu packages serialization)
  #:use-module (srfi srfi-13))

(define %strata-commit
  "0ad1f3d24c201765f14a0946cff9b4547b2c0daf")

(define (strata-resource-path name)
  (canonicalize-path
   (search-path %load-path (string-append "roquix/packages/strata/" name))))

(define %strata-hip-architectures
  '("gfx1030" "gfx1100" "gfx1101" "gfx1200" "gfx1201"))

(define %strata-ca-bundle
  (computed-file "strata-ca-certificates.crt"
    (with-imported-modules '((guix build utils))
      #~(begin
          (use-modules (guix build utils) (rnrs io ports))
          (call-with-output-file #$output
            (lambda (port)
              (for-each
               (lambda (certificate)
                 (display (call-with-input-file certificate get-string-all)
                          port))
               (find-files #$(file-append nss-certs "/etc/ssl/certs")
                           "\\.pem$"))))))))

(define-public strata-hip
  (package
    (name "strata-hip")
    (version "0.2.48")
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://codeload.github.com/Niko1221/Strata/tar.gz/"
             %strata-commit))
       (file-name (string-append "strata-" version ".tar.gz"))
       (sha256
        (base32 "0i2xkbfsq12f1lxfcz00pwsjhjwmwg1nyd5qaqx2130bc9fxkxqj"))
       (patches (list (strata-resource-path "strata-hip-setup.patch")
                      (strata-resource-path "strata-parser-timing.patch")
                      (strata-resource-path "strata-server-tests.patch")
                      (strata-resource-path "strata-shape-engines.patch")
                      (strata-resource-path "strata-gfx11-wave.patch")
                      (strata-resource-path "strata-0.2.48-server-tests.patch")))
       (modules '((guix build utils)))
       (snippet
        #~(begin
            ;; The optional control vector carries a separate Qwen model license.
            (delete-file-recursively "terminal/data/experimental-speed-projection")
            ;; The desktop card renderer bundles GT Walsheim Pro fonts.
            (delete-file-recursively "app/cards")))))
    (build-system cmake-build-system)
    (properties `((strata-commit . ,%strata-commit)))
    (arguments
     (list
      #:build-type "Release"
      #:configure-flags
      #~(list "-DSTRATA_ENABLE_HIP=ON"
         "-DSTRATA_ENABLE_CUDA=OFF"
         "-DSTRATA_BUILD_HY4=ON"
         "-DSTRATA_PORTABLE=ON"
         "-DSTRATA_BUILD_TESTS=OFF"
         "-DSTRATA_BUILD_CONVERSATION_TESTS=ON"
         #$(string-append "-DSTRATA_BUILD_ID="
                          (string-take (assq-ref (package-properties this-package)
                                                 'strata-commit)
                                       9))
         #$(string-append "-DCMAKE_HIP_ARCHITECTURES="
                          (string-join %strata-hip-architectures ";"))
         (string-append "-DCMAKE_C_COMPILER="
                        #$(file-append rocm-toolchain "/bin/clang"))
         (string-append "-DCMAKE_CXX_COMPILER="
                        #$(file-append rocm-toolchain "/bin/clang++"))
         (string-append "-DCMAKE_HIP_COMPILER="
                        #$(file-append rocm-toolchain "/bin/clang++"))
         (string-append "-DCMAKE_HIP_COMPILER_ROCM_ROOT="
                        #$rocm-hip-runtime)
         (string-append "-DSTRATA_ROCM_BITCODE_PATH="
                        #$(file-append rocm-device-libs "/amdgcn/bitcode"))
         (string-append "-DCMAKE_HIP_FLAGS=--rocm-path="
                        #$rocm-hip-runtime " --rocm-device-lib-path="
                        #$(file-append rocm-device-libs "/amdgcn/bitcode")))
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'enter-engine
            (lambda _
              (setenv "STRATA_SOURCE_DIR" (canonicalize-path "terminal"))
              (setenv "PYTHONDONTWRITEBYTECODE" "1")
              (chdir "engine")
              ;; Clang requires alignas before HIP's shared-storage attribute.
              (substitute* (append (find-files "src/inkling2/hip" "\\.h(pp)?$")
                                   (find-files "src/glimmer/hip" "\\.cuh$"))
                (("__shared__ (alignas\\([0-9]+\\))" _ alignment)
                 (string-append alignment " __shared__")))))
          ;; Glimmer requires its standalone project for HIP.  DeepSeek
          ;; accepts the same flags and builds its own HIP kernels.
          (add-after 'configure 'build-standalone-engines
            (lambda* (#:key configure-flags parallel-build? #:allow-other-keys)
              (for-each
               (lambda (name)
                 (apply invoke "cmake" "-S"
                        (string-append (getenv "STRATA_SOURCE_DIR")
                                       "/../engine/src/" name)
                        "-B" name "-DCMAKE_BUILD_TYPE=Release"
                        configure-flags)
                 (invoke "cmake" "--build" name "--target"
                         (string-append "strata-" name) "--parallel"
                         (number->string (if parallel-build? (parallel-job-count) 1))))
               '("dsv41" "glimmer"))))
          (add-after 'build-standalone-engines 'build-vision
            (lambda* (#:key configure-flags parallel-build? #:allow-other-keys)
              ;; The HIP reader falls back to a separate CPU-only executable.
              (for-each
               (lambda (directory hip?)
                 (apply invoke "cmake" "-S"
                        (string-append (getenv "STRATA_SOURCE_DIR") "/tools/vision")
                        "-B" directory "-DCMAKE_BUILD_TYPE=Release"
                        (string-append "-DSTRATA_VISION_HIP=" (if hip? "ON" "OFF"))
                        #$(string-append "-DSTRATA_VISION_HIP_ARCHS="
                                         (string-join %strata-hip-architectures ";"))
                        configure-flags)
                 (invoke "cmake" "--build" directory "--target" "strata-vision"
                         "--parallel"
                         (number->string (if parallel-build? (parallel-job-count) 1))))
               '("vision-cpu" "vision-hip") '(#f #t))))
          ;; The standalone HIP project names the .strata runtime target ncx.
          (add-after 'build-vision 'build-nemochonk
            (lambda* (#:key configure-flags parallel-build? #:allow-other-keys)
              (apply invoke "cmake" "-S"
                     (string-append (getenv "STRATA_SOURCE_DIR")
                                    "/../engine/src/nemochonk/hip")
                     "-B" "nemochonk" "-DCMAKE_BUILD_TYPE=Release"
                     #$(string-append "-DNC_HIP_ARCH="
                                      (string-join %strata-hip-architectures ";"))
                     configure-flags)
              (invoke "cmake" "--build" "nemochonk" "--target" "ncx"
                      "--parallel"
                      (number->string (if parallel-build?
                                          (parallel-job-count) 1)))))
          (add-before 'build 'build-qwen4-engine
            (lambda* (#:key configure-flags parallel-build? #:allow-other-keys)
              (let ((source (string-append (getenv "STRATA_SOURCE_DIR") "/../engine"))
                    (jobs (number->string (if parallel-build? (parallel-job-count) 1))))
                (apply invoke "cmake" "-S" source "-B" "q4-gguf"
                       "-DCMAKE_BUILD_TYPE=Release" "-DSTRATA_GEOMETRY=q4_lite"
                       configure-flags)
                (invoke "cmake" "--build" "q4-gguf" "--target" "strata"
                        "--parallel" jobs))))
          (replace 'build
            (lambda* (#:key parallel-build? #:allow-other-keys)
              (invoke "cmake"
                      "--build"
                      "."
                      "--target"
                      "strata-inkling" "strata-hy4"
                      "strata"
                      "strata-device"
                      "strata-gguf"
                      "strata-plan"
                      "conversation_cache_test"
                      "conversation_memory_test"
                      "file_expert_source_test"
                      "--parallel"
                      (number->string (if parallel-build?
                                          (parallel-job-count) 1)))))
          (replace 'check
            (lambda* (#:key tests? inputs #:allow-other-keys)
              (when tests?
                (setenv "SSL_CERT_FILE"
                        #$%strata-ca-bundle)
                ;; Build workers have no GPU; run device tests on the installed
                ;; package, while keeping CPU and server tests in the build.
                (invoke "cmake" "--build" "vision-cpu" "--target"
                        "strata-vision-arch-test" "strata-vision-own-test")
                (invoke "./vision-cpu/bin/strata-vision-arch-test")
                (invoke "./vision-cpu/own/strata-vision-own-test")
                (invoke "./vision-cpu/bin/strata-vision" "--version")
                (invoke "./vision-hip/bin/strata-vision-hip" "--version")
                (invoke "./q4-gguf/strata" "--version")
                (invoke "./dsv41/strata-dsv41" "--version")
                (invoke "./glimmer/strata-glimmer" "--version")
                (invoke "./nemochonk/strata-nemochonk" "--version")
                (invoke "./strata-hy4" "--version")
                (invoke "./src/inkling2/strata-inkling" "--version")
                (invoke "ctest" "--output-on-failure" "-R"
                        (string-append
                         "^(conversation_(cache|memory)|"
                         "file_expert_source)_test$"))
                (with-directory-excursion (getenv "STRATA_SOURCE_DIR")
                  ;; The mock engines run through generated shell scripts.
                  (substitute* (find-files "serve" "^test_((inkling|nemochonk|qwen4)_serve_e2e|ling32_.*)\\.py$")
                    (("#!/bin/sh") (string-append "#!" (which "sh"))))
                  ;; The Windows ZIP fixture uses strata.exe even on Linux.
                  (invoke "python3" "-c"
                          (string-append
                           "import setup,unittest; setup.EXE='strata.exe'; "
                           "unittest.main(module='tools.test_setup_amd')"))
                  (invoke "python3" "tools/test_setup_choices.py")
                  ;; Resolve tests.terminal fixtures before installed tests packages.
                  (call-with-output-file "tests/__init__.py" (const #t))
                  (invoke "python3" "-m" "pytest" "-q"
                          "serve/test_hy4_flash.py"
                          "serve/test_hy4_kind_unified_plan.py")
                  (invoke "python3"
                          "-m"
                          "unittest"
                          "discover"
                          "-s"
                          "serve"
                          "-p"
                          "test_*.py"))
                (invoke "python3"
                        (assoc-ref inputs "setup-tests")))))
          (replace 'install
            (lambda* (#:key inputs outputs #:allow-other-keys)
              (let* ((out (assoc-ref outputs "out"))
                     (bin (string-append out "/bin"))
                     (share (string-append out "/share/strata"))
                     (engine (string-append share "/engine"))
                     (source (getenv "STRATA_SOURCE_DIR")))
                (mkdir-p bin)
                (mkdir-p engine)
                (for-each (lambda (name)
                            (install-file name engine)
                            (let ((exe (basename name)))
                              (symlink (string-append engine "/" exe)
                                       (string-append bin "/" exe))))
                          '("strata" "strata-device" "strata-gguf"
                            "strata-plan" "strata-hy4" "src/inkling2/strata-inkling"
                            "vision-cpu/bin/strata-vision"
                            "vision-hip/bin/strata-vision-hip"
                            "dsv41/strata-dsv41"
                            "glimmer/strata-glimmer"
                            "nemochonk/strata-nemochonk"))
                (let ((qwen4 (string-append engine "/q4_lite")))
                  (install-file "q4-gguf/strata" qwen4)
                  (for-each (lambda (name)
                              (symlink (string-append "../" name)
                                       (string-append qwen4 "/" name)))
                            '("strata-vision" "strata-vision-hip")))
                (for-each (lambda (name)
                            (copy-recursively (string-append source "/" name)
                                              (string-append share "/" name)))
                          '("serve" "tools" "data" "strata_control" "strata_cli"))
                (for-each (lambda (name)
                            (install-file (string-append source "/" name)
                                          share))
                          '("setup.py" "requirements.txt" "requirements-monitor.txt"))
                ;; The DeepSeek sources carry Project Maya's MIT notice.
                (install-file (string-append source "/../LICENSE") share)
                (substitute* (string-append share "/LICENSE")
                  (("^Copyright .*" line)
                   (string-append "Copyright (c) 2026 Peasant Smith and the Project Maya contributors\n"
                                  line)))
                (install-file (string-append source "/../engine/src/glimmer/hip/LICENSE.gufo")
                              share)
                (for-each
                 (lambda (name)
                   (install-file (string-append source "/../engine/third_party/"
                                                name "/LICENSE")
                                 (string-append share "/third_party/" name)))
                 '("ggml" "stb"))
                (install-file (string-append source "/../engine/CMakeLists.txt") share)
                (copy-recursively (string-append source "/../engine/third_party/strata-gguf-py")
                                  (string-append share "/third_party/strata-gguf-py"))
                (invoke "python3"
                        "-c"
                        (string-append "import json,sys; json.dump({"
                         "'backend':'hip', 'source':'guix', 'version':sys.argv[2],"
                         "'archs':sys.argv[3].split(';'),"
                         "'vision':'gpu', 'lib_dirs':sys.argv[4:]},"
                         "open(sys.argv[1], 'w'))")
                        (string-append engine "/BUILD.json")
                        "0.1.100"
                        #$(string-join %strata-hip-architectures ";")
                        #$(file-append rocm-hip-runtime "/lib")
                        #$(file-append hipblas "/lib")
                        #$(file-append hipblaslt "/lib"))
                (for-each (lambda (entry)
                            (let ((program (string-append bin "/"
                                                          (car entry))))
                              (call-with-output-file program
                                (lambda (port)
                                  (format port
                                          "#!~a~%exec ~a ~a ~a \"$@\"~%"
                                          (which "sh")
                                          #$(file-append python "/bin/python3")
                                          (string-append share "/"
                                                         (cadr entry))
                                          (caddr entry))))
                              (chmod program #o755)
                              (wrap-program program
                                `("PATH" ":" prefix
                                  (,(string-append #$procps "/bin")))
                                `("GUIX_PYTHONPATH" ":" prefix
                                  (,(getenv "GUIX_PYTHONPATH")))
                                `("SSL_CERT_FILE" =
                                  (,#$%strata-ca-bundle))
                                '("PYTHONDONTWRITEBYTECODE" =
                                  ("1")))))
                          '(("strata-setup" "setup.py" "")
                            ("strata-server" "serve/server.py"
                             "--engine strata")))))))))
    (native-inputs (list (list "pkg-config" pkg-config)
                         (list "python-pytest" python-pytest)
                         (list "rocm-toolchain" rocm-toolchain)
                         (list "setup-tests"
                               (local-file (strata-resource-path
                                            "test_setup.py")))))
    (inputs (list bash-minimal
                  rocm-hip-runtime
                  hipblas
                  hipblas-common
                  hipblaslt
                  procps
                  python
                  python-numpy
                  python-jinja2
                  python-jsonschema
                  python-regex
                  python-pyyaml
                  python-tqdm
                  python-requests
                  python-pillow
                  python-psutil
                  python-zstandard))
    (supported-systems '("x86_64-linux"))
    (home-page "https://github.com/Niko1221/Strata")
    (synopsis "Local model inference with AMD HIP")
    (description
     "Strata runs Qwen4-35B-A3B, Qwen3.8-Flash-Next, Hy4-Flash, Inkling-2-Mini,
NemoChonk-Nano-95B-A7B, Muse-Glimmer 1.5 30B, and DeepSeek-V4.1-Flash-1214
using GPU memory, system RAM, and SSD storage.
This package provides AMD HIP engines, CPU and HIP image encoders, model
preparation tools, and a local web server with OpenAI- and Anthropic-compatible
APIs.  Model weights are downloaded separately into user-selected storage.")
    (license (list license:expat license:silofl1.1))))

(define-public strata-hip-rocktakey
  (let ((commit "2e1071fe59650fc3db76e00fc7aa9db6c689a014"))
    (package
      (inherit strata-hip)
      (name "strata-hip-rocktakey")
      (version (git-version (package-version strata-hip) "1" commit))
      (source
       (origin
         (inherit (package-source strata-hip))
         (uri (string-append "https://codeload.github.com/ROCKTAKEY/Strata/tar.gz/"
                             commit))
         (file-name (string-append name "-" version ".tar.gz"))
         (sha256
          (base32 "1qx2g4n5qfridrs5syfzy9lkh84vpa3nd68ydkryxsjagqdx532y"))))
      (properties `((strata-commit . ,commit)))
      (home-page "https://github.com/ROCKTAKEY/Strata")
      (synopsis "AMD HIP inference with NemoChonk and Qwen optimizations")
      (description
       "Strata runs language models locally using AMD HIP, system RAM, and
SSD storage.  ROCKTAKEY's fork optimizes prompt processing, token generation,
and attention selection for NemoChonk Compact on AMD RDNA 3 GPUs.  For Qwen
it adds optional direct reads of packed experts, optimized IQ3_S rows, and
reuse of long document prefixes.  It includes model preparation tools, image
encoders, and a local server with OpenAI- and Anthropic-compatible APIs.
Model weights are downloaded separately."))))
