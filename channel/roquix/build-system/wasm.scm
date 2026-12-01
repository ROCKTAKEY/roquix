(define-module (roquix build-system wasm)
  #:use-module (guix build-system)
  #:use-module (guix build-system gnu)
  #:use-module (guix gexp)
  #:use-module (guix utils)
  #:use-module (roquix build-system node)
  #:export (node-emscripten-build-system wasi-clang-build-system))

;; Extend the base phases before applying the package's phase replacements.
(define (lower-with-toolchain base name arguments native-inputs standard phases)
  (apply (build-system-lower base) name
         #:native-inputs native-inputs
         #:phases #~(let ((%standard-phases #$standard)) #$phases)
         (strip-keyword-arguments
          '(#:native-inputs #:phases #:emscripten #:emsdk-layout? #:wasi-clang)
          arguments)))

(define* (lower-emscripten name #:key
                           (emscripten (@ (roquix packages wasm) emscripten-4))
                           emsdk-layout? (native-inputs '())
                           (phases #~%standard-phases) #:allow-other-keys #:rest args)
  (lower-with-toolchain
   node-lock-build-system name args
   (cons (list "emscripten" emscripten) native-inputs)
   #~(modify-phases %standard-phases
       (add-after 'unpack 'configure-emscripten
         (lambda _
           (setenv "EM_CACHE" (string-append (getcwd) "/em-cache"))
           ;; inwasm and node-sixel expect the directory layout of emsdk.
           #$@(if emsdk-layout?
                  (list #~(let ((sdk (string-append (getcwd) "/emsdk")))
                            (mkdir-p (string-append sdk "/upstream"))
                            (symlink #$(file-append emscripten "/share/emscripten/llvm-bin")
                                     (string-append sdk "/upstream/bin"))
                            (call-with-output-file (string-append sdk "/emsdk_env.sh") newline)
                            (setenv "PATH" (string-append sdk "/upstream/bin:" (getenv "PATH")))
                            (setenv "INWASM_EMSDK_PATH" sdk)))
                  '()))))
   phases))

(define node-emscripten-build-system
  (build-system
    (name 'node-emscripten)
    (description "Build locked Node.js workspaces with Emscripten")
    (lower lower-emscripten)))

(define* (lower-wasi name #:key
                     (wasi-clang (@ (nongnu packages wasm) wasm32-wasi-clang-toolchain))
                     (native-inputs '()) (phases #~%standard-phases)
                     #:allow-other-keys #:rest args)
  (lower-with-toolchain
   gnu-build-system name args
   (cons (list "wasi-clang" wasi-clang) native-inputs)
   #~(modify-phases %standard-phases
       (add-after 'unpack 'configure-wasi-clang
         (lambda _
           (setenv "WASM_CFLAGS"
                   (string-append "-target wasm32-wasi --sysroot="
                                  #$wasi-clang "/wasm32-wasi")))))
   phases))

(define wasi-clang-build-system
  (build-system
    (name 'wasi-clang)
    (description "Build WebAssembly with Clang and its WASI sysroot")
    (lower lower-wasi)))
