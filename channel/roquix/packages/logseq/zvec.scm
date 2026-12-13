(define-module (roquix packages logseq zvec)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix build-system gnu)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages node)
  #:use-module (gnu packages perl)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages python)
  #:use-module (gnu packages version-control)
  #:use-module (roquix packages npm-origins))

(define (archive url name hash)
  (origin
    (method url-fetch)
    (uri url)
    (file-name name)
    (sha256 (base32 hash))))

(define (github repo commit hash)
  (archive (string-append "https://codeload.github.com/" repo "/tar.gz/" commit)
           (string-append (basename repo) "-" (substring commit 0 8) ".tar.gz")
           hash))

;; Submodules pinned by zvec-node and its nested zvec checkout.
(define %sources
  (list
   (list "src/zvec"
         (github "alibaba/zvec" "815a6783ff78b25926087af7a1b778582d78f848"
                       "04rsps38ib9zi9dpb09q54wiwscvmx28js0r7xgqwsjssfaanrkw"))
   (list "src/zvec/thirdparty/FastPFOR/FastPFOR-0.4.0"
         (github "fast-pack/FastPFOR" "2be1f976935b8ff9296b029f574d7f964be9d35d"
                       "1i323snj6665v6g49sqdi7d01h62ydnpdq3421df88y4ahpmd24v"))
   (list "src/zvec/thirdparty/RaBitQ-Library/RaBitQ-Library-0.1"
         (github "VectorDB-NTU/RaBitQ-Library" "858b0d6c480766d0e4f08fc5e02f34b53d698fad"
                       "0pqzccginkf79kfmy062r4ma1aphaflihl60g74f8zy5a0g6v40q"))
   (list "src/zvec/thirdparty/antlr/antlr4"
         (github "antlr/antlr4" "7a3f40bc341ddfb463d6e0aa1a6265064d020cb6"
                       "15lkfv1icjvda5gz4diasrzxpczymh0gcpf8jy9i8p4964m2np50"))
   (list "src/zvec/thirdparty/arrow/apache-arrow-21.0.0"
         (github "apache/arrow" "ee4d09ebef61c663c1efbfa4c18e518a03b798be"
                       "0bn90s98k4bpm2npqm12c0465gv7ql15d07ib966dznavzd7nrmm"))
   (list "src/zvec/thirdparty/cppjieba/cppjieba-5.6.7"
         (github "yanyiwu/cppjieba" "b3602bef7d1f67521a61788a74fb5801a0e62cd3"
                       "1wyfxy990s6j7nx8sqdhpgajzkyvd435hkld7vm3c4rf7a4xvnvi"))
   (list "src/zvec/thirdparty/gflags/gflags-2.2.2"
         (github "gflags/gflags" "e171aa2d15ed9eb17054558e0b3a6a413bb01067"
                       "1j2skjs3yvni9wzzbfyz36dsyj077l3pc57bd3kv1khhybkmh3xj"))
   (list "src/zvec/thirdparty/glog/glog-0.5.0"
         (github "google/glog" "8f9ccfe770add9e4c64e9b25c102658e3c763b73"
                       "0w4y7p5y9g4vpjpy72kcwh268i92rgib00m1y8v5v6d4zwa7qp5v"))
   (list "src/zvec/thirdparty/googletest/googletest-1.10.0"
         (github "google/googletest" "703bd9caab50b139428cea1aaff9974ebee5742e"
                       "0b9l3j707va9166jh86y8xnk41qi4vz1c1kdb9b36fbvln1inyyi"))
   (list "src/zvec/thirdparty/limonp/limonp-v1.0.2"
         (github "yanyiwu/limonp" "9d74077dfcdf8073536c97a00bb79d7a3c3fdaba"
                       "06vkmbpnn1bm12cl0qhv5y4gychjp6vk1imkmjvhm407wnnngzrg"))
   (list "src/zvec/thirdparty/lz4/lz4-1.9.4"
         (github "lz4/lz4" "5ff839680134437dbf4678f3d0c7b371d84f4964"
                       "17jas9qiqys22jh57bbksvnzazmb1jhhdn4yplsqq9avc3wjdf8i"))
   (list "src/zvec/thirdparty/magic_enum/magic_enum-0.9.7"
         (github "Neargye/magic_enum" "83ab7f4f578bd00e1026a7cd9f7baa4f1a62cbeb"
                       "0k4yxncxcy0gj46aads7dvyp0zybma85nyjbsg9ry81aajfcybsg"))
   (list "src/zvec/thirdparty/protobuf/protobuf-3.21.12"
         (github "protocolbuffers/protobuf" "f0dc78d7e6e331b8c6bb2d5283e06aa26883ca7c"
                       "14y8hj1y9xxs76j4rgn1r7ji7ndpyb3i3x6q6cr29gs1zdhvb56m"))
   (list "src/zvec/thirdparty/rocksdb/rocksdb-8.1.1"
         (github "facebook/rocksdb" "6a436150417120a3f9732d65a2a5c2b8d19b60fc"
                       "115gv23axmss0f2qklj94lpvhlza27iv9kila1v5llqizc5b07mb"))
   (list "src/zvec/thirdparty/sparsehash/sparsehash-2.0.4"
         (github "sparsehash/sparsehash" "f93c0c69e959c1c77611d0ba8d107aa971338811"
                       "0d5yxy5qhnl5m8ikqgp0y3hv6bsvcpsk71afkniqs7izihlbm1kl"))
   (list "src/zvec/thirdparty/yaml-cpp/yaml-cpp-0.6.3"
         (github "jbeder/yaml-cpp" "9a3624205e8774953ef18f57067b3426c1c5ada6"
                       "1yizliw6khvhfg1gg2pf3iq92j3bwl4k0dwf6w1jcs9756ym97z3"))
   (list "node_modules/node-addon-api" npm-node-addon-api@8.9.0)))

;; Arrow verifies these archives against cpp/thirdparty/versions.txt.
(define %arrow-sources
  (list
   (list "ARROW_BOOST_URL"
         (archive "https://github.com/boostorg/boost/releases/download/boost-1.88.0/boost-1.88.0-cmake.tar.gz"
                  "arrow-BOOST.tar.gz"
                  "154ngc8yh14q1c43x7icxxgm4gngcl0nr26zix2grv511gs51snw"))
   (list "ARROW_RAPIDJSON_URL"
         (archive "https://github.com/miloyip/rapidjson/archive/232389d4f1012dddec4ef84861face2d2ba85709.tar.gz"
                  "arrow-RAPIDJSON.tar.gz"
                  "01j80s8d0xdfsnga312rvh2jpkqc9s0ap2fmkc28wk24dnd0ladr"))
   (list "ARROW_RE2_URL"
         (archive "https://github.com/google/re2/archive/2022-06-01.tar.gz"
                  "arrow-RE2.tar.gz"
                  "03xb8vlvw2259z6la52v5cpzvmm7imvklzn2z2y5qbh7190n377q"))
   (list "ARROW_THRIFT_URL"
         (archive "https://archive.apache.org/dist/thrift/0.22.0/thrift-0.22.0.tar.gz"
                  "arrow-THRIFT.tar.gz"
                  "1rd1z06s0r6wb47dp9d7xpgfh9ys6j7c74mb4yghv5l7ax2hwjkr"))
   (list "ARROW_UTF8PROC_URL"
         (archive "https://github.com/JuliaStrings/utf8proc/archive/v2.10.0.tar.gz"
                  "arrow-UTF8PROC.tar.gz"
                  "0dpi8gvkxcv0c488f23rcwda7flw7qiv2pdwh2gwlvdakmiinkvg"))
   (list "ARROW_XSIMD_URL"
         (archive "https://github.com/xtensor-stack/xsimd/archive/13.0.0.tar.gz"
                  "arrow-XSIMD.tar.gz"
                  "18qh26jbcbmb4d13zw7zmvca2w8n1bbq9m6hi26s7bz7qg8bmnwb"))
   (list "ARROW_ZLIB_URL"
         (archive "https://zlib.net/fossils/zlib-1.3.1.tar.gz"
                  "arrow-ZLIB.tar.gz"
                  "08yzf8xz0q7vxs8mnn74xmpxsrs6wy0aan55lpmpriysvyvv54ws"))
   ))

(define-public zvec-node
  (package
    (name "zvec-node")
    (version "0.5.0")
    (source (github "zvec-ai/zvec-node" "1624b242cb48a1ae6a447661075ed81fa62141c7"
                       "1fhm4341iqcnj3gsdxv9xl0h54i3mlvkwxfbb1h5iddkjpi9vvrc"))
    (build-system gnu-build-system)
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'unpack-dependencies
            (lambda* (#:key inputs #:allow-other-keys)
              (for-each
               (lambda (directory)
                 (mkdir-p directory)
                 (invoke "tar" "xf" (assoc-ref inputs directory)
                         "--strip-components=1" "-C" directory))
               '#$(map car %sources))
              (for-each (lambda (key) (setenv key (assoc-ref inputs key)))
                        '#$(map car %arrow-sources))
              (substitute* "src/zvec/thirdparty/arrow/CMakeLists.txt"
                (("^ProcessorCount.*$") (format #f "set(NPROC ~a)~%" (parallel-job-count)))
                (("LOG_(BUILD|CONFIGURE) ON") ""))))
          (replace 'configure
            (lambda _
              (setenv "CC" "gcc")
              (setenv "CXX" "g++")
              (setenv "HOME" (getcwd))
              (invoke "cmake" "-S" "." "-B" "build"
                      "-DCMAKE_BUILD_TYPE=Release"
                      (string-append "-DCMAKE_JS_INC=" #$node "/include/node")
                      (string-append "-DZVEC_BUILD_JOBS=" (number->string (parallel-job-count))))))
          (replace 'build
            (lambda _ (invoke "cmake" "--build" "build")))
          (replace 'check
            (lambda _
              (invoke "node" "-e" "require('./build/zvec_node_binding.node')")))
          (replace 'install
            (lambda _
              (install-file "build/zvec_node_binding.node" #$output)
              (install-file "build/zvec-build/lib/libzvec_diskann_plugin.so" #$output)
              (copy-recursively "build/jieba_dict" (string-append #$output "/jieba_dict")))))))
    (native-inputs
     (append %sources %arrow-sources
             (list (list "cmake" cmake-minimal) (list "node" node)
                   (list "pkg-config" pkg-config) (list "perl" perl)
                   (list "python" python) (list "git" git-minimal))))
    (inputs (list libaio))
    (supported-systems '("x86_64-linux"))
    (home-page "https://github.com/zvec-ai/zvec-node")
    (synopsis "Node.js bindings for the Zvec vector database")
    (description "These bindings provide an embedded vector index for semantic search.")
    (license license:asl2.0)))
