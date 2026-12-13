(define-module (roquix build-system cargo-wasm-bindgen)
  #:use-module (guix build-system)
  #:use-module (guix build-system cargo)
  #:use-module (guix gexp)
  #:use-module (guix utils)
  #:use-module (roquix packages wasm-module)
  #:export (cargo-wasm-bindgen-build-system))

(define* (lower name #:key wasm-modules wasm-target
                (sysroot (module-ref (resolve-interface '(roquix packages wasm))
                                     'rust-wasm-sysroot-1.95))
                (linker (@ (gnu packages llvm) lld-22))
                (rust (@ (gnu packages rust) rust-1.95))
                (phases #~%standard-phases) #:allow-other-keys #:rest arguments)
  (define standard
    #~(modify-phases %standard-phases
        (replace 'build
          (lambda _
            (setenv "RUSTFLAGS"
                    (string-append "--sysroot=" #$sysroot " -C linker="
                                   #$(file-append linker "/bin/wasm-ld")))
            (setenv "CARGO_BUILD_JOBS" (number->string (parallel-job-count)))
            #$@(map (lambda (module)
                      #~(begin
                          (invoke "cargo" "build" "--offline" "--release"
                                "--target" "wasm32-unknown-unknown" "--package"
                                #$(wasm-module-crate module)
                                #$@(if (wasm-module-default-features? module) '() '("--no-default-features"))
                                #$@(if (null? (wasm-module-features module)) '()
                                       (list "--features"
                                             (string-join (wasm-module-features module) ","))))
                          (copy-file #$(string-append "target/wasm32-unknown-unknown/release/"
                                                      (wasm-module-artifact module) ".wasm")
                                     #$(string-append (wasm-module-stem module) ".wasm"))))
                    wasm-modules)))
        (replace 'install
          (lambda* (#:key outputs #:allow-other-keys)
            #$@(map (lambda (module)
                      #~(invoke "wasm-bindgen" "--target" #$wasm-target "--out-dir"
                                (string-append (assoc-ref outputs "out") "/"
                                               #$(wasm-module-destination module))
                                "--out-name" #$(wasm-module-stem module)
                                #$(string-append (wasm-module-stem module) ".wasm")))
                    wasm-modules)))))
  (apply (build-system-lower cargo-build-system) name
         #:rust rust
         #:install-source? #f
         #:phases #~(let ((%standard-phases #$standard)) #$phases)
         (strip-keyword-arguments
          '(#:rust #:wasm-modules #:wasm-target #:sysroot #:linker #:phases) arguments)))

(define cargo-wasm-bindgen-build-system
  (build-system
    (name 'cargo-wasm-bindgen)
    (description "Build Cargo crates with wasm-bindgen JavaScript bindings")
    (lower lower)))
