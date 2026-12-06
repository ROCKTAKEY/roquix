(define-module (roquix packages bb wasm)
  #:use-module (gnu packages node)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module (roquix packages node-wasm)
  #:export (bb-tsx-lexer bb-llhttp bb-llhttp-6))

(define (github-source repository revision hash)
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/" repository "/tar.gz/" revision))
    (file-name (string-append (basename repository) "-" revision ".tar.gz"))
    (sha256 (base32 hash))))

(define bb-tsx-lexer
  (package
    (inherit es-module-lexer-wasm)
    (version "1.5.4")
    (source (github-source "guybedford/es-module-lexer" version
                           "06gddf4pfwg4x9plww38jvahn1smxhjr3mp8f9154hn3ddx3ryqs"))
    (arguments
     (substitute-keyword-arguments (package-arguments es-module-lexer-wasm)
       ((#:phases phases)
        #~(modify-phases #$phases
            (replace 'build
              (lambda _
                (invoke "emcc" "src/lexer.c" "-Oz" "-flto" "--no-entry"
                        "-sSTANDALONE_WASM=1" "-sALLOW_MEMORY_GROWTH=1"
                        "-sEXPORTED_FUNCTIONS=['_parse','_sa','_e','_ri','_re','_it','_is','_ie','_ss','_ip','_se','_ai','_id','_es','_ee','_els','_ele','_f','_ms','___heap_base']"
                        "-o" "lexer.wasm")))
            (replace 'check
              (lambda _ (invoke "node" "-e" "new WebAssembly.Module(require('fs').readFileSync('lexer.wasm'))")))
            (replace 'install
              (lambda _ (install-file "lexer.wasm" #$output)))))))))

(define bb-llhttp
  (package
    (inherit es-module-lexer-wasm)
    (name "bb-llhttp-wasm")
    (version "7.30.2")
    (source (github-source "nodejs/undici" (string-append "v" version)
                           "10va0n1wcvymfr56nwsp2dr7d4kciy9gg67wwwwx1j1zn1ffl9pn"))
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (replace 'build
                 (lambda _
                   (setenv "EMCC_CORES" "4")
                   (for-each
                    (lambda (simd?)
                      (apply invoke "emcc" "-O3" "-Ideps/llhttp/include" "--no-entry"
                             "-sSTANDALONE_WASM=1" "-sERROR_ON_UNDEFINED_SYMBOLS=0"
                             "-Wl,--export-dynamic" "-Wl,--export=malloc" "-Wl,--export=free"
                             (append (if simd? '("-msimd128") '())
                                     (find-files "deps/llhttp/src" "\\.c$")
                                     (list "-o" (if simd? "llhttp_simd.wasm" "llhttp.wasm")))))
                    '(#f #t))))
               (replace 'check
                 (lambda _
                   (invoke "node" "-e" "const fs=require('fs');for(const path of ['llhttp.wasm','llhttp_simd.wasm']){const m=new WebAssembly.Module(fs.readFileSync(path));if(!WebAssembly.Module.exports(m).some(e=>e.name==='llhttp_execute'))throw Error(path)}")))
               (replace 'install
                 (lambda _
                   (for-each (lambda (f) (install-file f #$output))
                             '("llhttp.wasm" "llhttp_simd.wasm")))))))
    (home-page "https://github.com/nodejs/undici")
    (synopsis "HTTP parser modules for Undici")
    (description "This package compiles Undici's llhttp parser from C for WebAssembly.")))

(define bb-llhttp-6
  (package
    (inherit bb-llhttp)
    (version "6.29.1")
    (source (github-source "nodejs/undici" (string-append "v" version)
                           "05w6nahyspm1hfrd799z6626xj3d2qzbzcif6vx0qar6cn3z6xhb"))))
