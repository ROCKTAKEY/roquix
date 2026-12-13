(define-module (roquix packages onnxruntime-node)
  #:use-module (gnu packages calendar)
  #:use-module (gnu packages cpp)
  #:use-module (gnu packages machine-learning)
  #:use-module (gnu packages node)
  #:use-module (gnu packages python)
  #:use-module (gnu packages node-xyz)
  #:use-module (guix build-system cmake)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages))

;; Keep the keys from cmake/deps.txt for dependencies built by FetchContent.
(define (cpu-source key url hash)
  (cons key
        (origin
          (method url-fetch)
          (uri url)
          (file-name (string-append key "-" (basename url)))
          (sha256 (base32 hash)))))

(define %onnxruntime-cpu-sources
  (list
   (cpu-source "abseil_cpp"
     "https://github.com/abseil/abseil-cpp/archive/refs/tags/20250814.0.zip"
     "1zys4v00855nzl88m5yr45cfa8la65n5vk2v6vgm7jyqh9kczgdj")
   (cpu-source "eigen"
     "https://github.com/eigen-mirror/eigen/archive/1d8b82b0740839c0de7f1242a3585e3390ff5f33/eigen-1d8b82b0740839c0de7f1242a3585e3390ff5f33.zip"
     "1c0y8rf1q853hzbd4fl8060h0jzidcfp5sxfkmk34wgra5ixfq3a")
   (cpu-source "flatbuffers"
     "https://github.com/google/flatbuffers/archive/refs/tags/v23.5.26.zip"
     "1qcmxgp1zylai450crf1z72kna95agq8parldir1mzbj0w65igap")
   (cpu-source "microsoft_gsl"
     "https://github.com/microsoft/GSL/archive/refs/tags/v4.2.1.zip"
     "0xk0ga77il9xfb7g0rpks19yb28xn24sa1hdk5hwbrgnynaisaf9")
   (cpu-source "mp11"
     "https://github.com/boostorg/mp11/archive/refs/tags/boost-1.82.0.zip"
     "16f8mbv8smpzhssdiwl6zlcn8mcggw3fs1rcw0ja6ff48kf1nhw1")
   (cpu-source "onnx"
     "https://github.com/onnx/onnx/archive/refs/tags/v1.22.0.zip"
     "1qrbdxjz84isxqqfa7jpzjywk6k9s0k628iiw14i56jj6cfiihcd")
   (cpu-source "protobuf"
     "https://github.com/protocolbuffers/protobuf/releases/download/v33.6/protobuf-33.6.tar.gz"
     "0m8k4ff9slv7dxaxvk7f5dcn2sxqsjmqn4rj0q89nzlnqxyqsj8n")
   (cpu-source "pytorch_cpuinfo"
     "https://github.com/pytorch/cpuinfo/archive/66ee79c038d70dad9f08705b2c9b3e58f6d8f512.zip"
     "1791b7z2p38w8wlia2c0rfgxv96m90psbgbp6nzfjwp07qk48c5r")
   (cpu-source "re2"
     "https://github.com/google/re2/archive/refs/tags/2024-07-02.zip"
     "07n73mjajba0g7b6pczyy9kjqrj010nv4jjq707yin6wzdazwdd8")))

;; The Node binding requests API 31.  Guix's 1.22 build provides API 22.
(define-public onnxruntime-cpu
  (package
    (inherit onnxruntime)
    (name "onnxruntime-cpu")
    (version "1.31.1")
    (synopsis "CPU inference library for ONNX models")
    (description
     "This package provides the ONNX Runtime shared library and C and C++
headers for running Open Neural Network Exchange (ONNX) models on the CPU.")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://codeload.github.com/microsoft/onnxruntime/tar.gz/refs/tags/v"
                           version))
       (file-name (string-append "onnxruntime-" version ".tar.gz"))
       (sha256 (base32 "17lk13p74fwhvckqshxf354v58yr34rxzswy7kkx2bw7jy5vzzwj"))))
    (outputs '("out"))
    (arguments
     (list #:tests? #f ; The installed Node binding runs a CPU inference test.
           #:configure-flags
           #~(list "-Donnxruntime_BUILD_SHARED_LIB=ON"
                   "-Donnxruntime_BUILD_UNIT_TESTS=OFF"
                   "-Donnxruntime_USE_FULL_PROTOBUF=ON")
           #:phases
           #~(modify-phases %standard-phases
               (add-after 'unpack 'use-local-sources
                 (lambda _
                   (chdir "cmake")
                   (for-each
                    (lambda (key archive)
                      (substitute* "deps.txt"
                        (((string-append "^" key ";[^;]+;"))
                         (string-append key ";" archive ";"))))
                    '#$(map car %onnxruntime-cpu-sources)
                    (list #$@(map cdr %onnxruntime-cpu-sources))))))))
    (inputs (list date nlohmann-json safeint))
    (native-inputs (list python-wrapper))
    (propagated-inputs '())))

(define-public onnxruntime-node
  (package
    (name "onnxruntime-node")
    (version (package-version onnxruntime-cpu))
    (source (package-source onnxruntime-cpu))
    (build-system gnu-build-system)
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (replace 'build
                 (lambda _
                   (apply invoke "c++" "-std=c++20" "-shared" "-fPIC" "-O2"
                          "-DNAPI_VERSION=6" "-DORT_API_MANUAL_INIT"
                          (string-append "-I" #$node-lts "/include/node")
                          (string-append "-I" #$(package-source node-addon-api))
                          "-Iinclude/onnxruntime/core/session"
                          (append (find-files "js/node/src" "[.]cc$")
                                  (list "-lonnxruntime" "-o" "onnxruntime_binding.node")))))
               (replace 'check
                 (lambda* (#:key tests? #:allow-other-keys)
                   (when tests?
                     (invoke "node" "-e" "require('./onnxruntime_binding.node')"))))
               (replace 'install
                 (lambda _
                   (install-file "onnxruntime_binding.node" (string-append #$output "/lib")))))))
    (native-inputs (list node-lts))
    (inputs (list onnxruntime-cpu))
    (home-page (package-home-page onnxruntime-cpu))
    (synopsis "Node.js CPU binding for ONNX Runtime")
    (description "This native binding lets Node.js applications run ONNX models
using the CPU execution provider.")
    (license license:expat)))
