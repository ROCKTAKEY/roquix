(define-module (roquix packages zig-bootstrap)
  #:use-module (gnu packages llvm)
  #:use-module (gnu packages zig)
  #:use-module (guix base16)
  #:use-module (guix build-system cmake)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module (srfi srfi-1))

;; Compiler transitions used by Debian's zig-wasm-bootstrap.  Start at the
;; source-bootstrapped Guix compiler and compile directly through C at each
;; transition.  No stage executes the WebAssembly binary in the upstream tree.
(define (compiler-step previous revision commit digest)
  (package
    (inherit zig-0.16)
    (name "zig-bootstrap-c")
    (version (git-version "0.16.0" (number->string revision) commit))
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeberg.org/ziglang/zig/archive/" commit ".tar.gz"))
              (sha256 (base16-string->bytevector digest))))
    (outputs '("out"))
    (build-system gnu-build-system)
    (arguments
     (list
      #:tests? #f
      #:phases
      #~(modify-phases %standard-phases
          (replace 'configure
            (lambda _
              (delete-file "stage1/zig1.wasm")
              (setenv "ZIG_GLOBAL_CACHE_DIR" "/tmp/zig-cache")
              (copy-file "stage1/config.zig.in" "config.zig")
              (substitute* "config.zig"
                (("@RESOLVED_ZIG_VERSION@") "0.17.0-dev.bootstrap")
                (("have_llvm = true") "have_llvm = false")
                (("dev = .core") "dev = .bootstrap")
                (("value_interpret_mode = .direct") "value_interpret_mode = .by_name"))
              #$(if (= revision 1490)
                    #~(invoke "patch" "-p1" "-i"
                              #$(local-file (search-path %load-path
                                             "roquix/packages/opencode-rune/zig-soft-f80-align.patch")))
                    #~#t)))
          (replace 'build
            (lambda _
              (define common
                (list "--zig-lib-dir" "lib" "-ofmt=c" "-OReleaseSmall"
                      "-target" #$(if (string=? (%current-system) "aarch64-linux")
                                      "aarch64-linux-gnu" "x86_64-linux-gnu")))
              (apply invoke "zig" "build-exe" "-lc" "-femit-bin=zig2.c"
                     (append common '("--dep" "build_options")
                             '#$(if (< revision 1288) '("--dep" "aro") '())
                             '("-Mroot=src/main.zig" "-Mbuild_options=config.zig")
                             '#$(if (< revision 1288) '("-Maro=lib/compiler/aro/aro.zig") '())))
              (apply invoke "zig" "build-obj" "-femit-bin=compiler_rt.c"
                     (append common '("-Mroot=lib/compiler_rt.zig")))
              (when #$(= revision 968)
                (copy-file #$(file-append previous "/include/zig.h") "stage1/zig.h"))
              (invoke "clang" "-O0" "-std=c99" "-fno-strict-aliasing" "-fno-stack-protector"
                      "-Wno-everything" "-Istage1"
                      "-Wl,-z,stack-size=0x10000000" "-pthread"
                      "zig2.c" "compiler_rt.c" "-lm" "-o" "zig")))
          (replace 'install
            (lambda _
              (install-file "zig" (string-append #$output "/bin"))
              #$(if (= revision 652)
                    #~(install-file "stage1/zig.h" (string-append #$output "/include"))
                    #~#t))))))
    (inputs '())
    (native-inputs (list previous clang-22))))

(define bootstrap-compiler
  (fold (lambda (step previous) (apply compiler-step previous step))
        zig-0.16
        '(
          (203 "0738895237387b34b474db8fd3199efece730420"
               "8e1f23d8fae5c3d71a76ca7bc7d29b69d8fbc6b26c4d66aaa6e5e1cd19ad23a5")
          (640 "5ed8e9324e77d0c94d7f5ad80025aa22f4a2eea8"
               "67583b2ed5dcb92cc08db2028c63f59aaa23f8f0c6881167acd2a2939017ed29")
          (642 "9e80795623aa826ec03d014ccf767ea30156d699"
               "f6f8c8dd4365a807c256409a8c46282f3dd04ed4a1831167841648beebc809d0")
          (652 "3f1dead2fc5922b588fbfb108f421ca957d6934a"
               "330078c05f896308e7c9fb1a419543e5e47e489521209a570f88b1f82a222f7f")
          (968 "c152fa02b7fd98be7ae37fd3e216cb714ed0a119"
               "e7a97cabcdfcf16ef94459a6bd4e83d6ec13f8c1f9837262d2c9841dbedcd7cd")
          (1288 "ca72c56e0c93e8ebe4ab7533a8c1ae65c3767b95"
               "b21ef5da22e6807a298ae680d2360eefafb49d12c717a71eba6deda81f3eceea")
          (1428 "b203181a8a12c3cef0d9e11269c777bf677cb5aa"
               "d396e57a846d1feed4c6e72b760ff5e146cc51bfab08c89a9b66a79ff2905285")
          (1490 "865f329e4f9fd097bb9739566045f9b7179521c4"
               "179b19a91c1803d61461c1a342430aea50439a51d1a8dcc7acbac0912100676c")
          (1501 "47396c903cb118df9e5562f383026b0f460d38f6"
               "8abac8b6cfd1805723a9a28a281d058af28240a6583d97ff92e90eeff9909212"))))

(define-public zig-0.17
  (package
    (inherit zig-0.16)
    (version "0.17.0")
    (source (origin
              (method url-fetch)
              (uri "https://ziglang.org/download/0.17.0/zig-0.17.0.tar.xz")
              (sha256 (base32 "1gca1gnvwqixkf1z3lm9ar184bvr0049ib4vabb00dq4ixrg3ixn"))))
    (outputs '("out"))
    (arguments
     (list
      #:configure-flags
      #~(list "-DZIG_USE_LLVM_CONFIG=ON" "-DZIG_SHARED_LLVM=ON"
              "-DZIG_VERSION=0.17.0" "-DCMAKE_C_COMPILER=clang")
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'use-native-bootstrap
            (lambda _
              (delete-file "stage1/zig1.wasm")
              (setenv "ZIG_GLOBAL_CACHE_DIR" "/tmp/zig-cache")
              (setenv "ZIG_SOURCE_LIB" (canonicalize-path "lib"))
              ;; Compile the full driver through the C backend. CMake links it
              ;; with the packaged LLVM, LLD and Clang using the host linker.
              (substitute* "stage1/config.zig.in"
                (("dev = .core") "dev = .full"))
              (substitute* "CMakeLists.txt"
                (("COMMAND zig1 ") "COMMAND zig ")
                (("DEPENDS zig1 ") "DEPENDS ")
                (("^  \"\\$\\{PROJECT_SOURCE_DIR\\}/lib\"") "")
                (("^  build-(exe|obj) -ofmt=c" _ kind)
                 (string-append "  build-" kind " --zig-lib-dir \"${PROJECT_SOURCE_DIR}/lib\" -ofmt=c")))))
          (replace 'build
            (lambda _
              (invoke "cmake" "--build" "." "--target" "zig2" "--parallel"
                      (number->string (parallel-job-count)))))
          (replace 'install
            (lambda _
              (rename-file "zig2" "zig")
              (install-file "zig" (string-append #$output "/bin"))
              (copy-recursively (getenv "ZIG_SOURCE_LIB") (string-append #$output "/lib/zig"))))
          (delete 'check)
          (add-after 'install 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (let ((zig (string-append #$output "/bin/zig")))
                  (invoke zig "version")
                  (call-with-output-file "smoke.zig"
                    (lambda (port) (display "test { try @import(\"std\").testing.expect(2+2==4); }" port)))
                  (invoke zig "test" "smoke.zig"))))))))
    (inputs (modify-inputs (package-inputs zig-0.16)
              (replace "clang" clang-22)
              (replace "lld" lld-22)))
    (native-inputs (list bootstrap-compiler llvm-22))))
