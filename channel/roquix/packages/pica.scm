(define-module (roquix packages pica)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages node)
  #:use-module (gnu packages python)
  #:use-module (roquix build-system node))

(define (archive url name hash)
  (origin (method url-fetch) (uri url) (file-name name)
          (sha256 (base32 hash))))

(define-public pica-image-filters-wasm
  (package
    (name "pica-image-filters-wasm")
    (version "7.1.1")
    (source (archive "https://codeload.github.com/nodeca/pica/tar.gz/4228a45898036ab7cf0232d1ee4a70e0c3579d28"
                     "pica-7.1.1.tar.gz"
                     "1rgpc8dn3mxd7fnbscm0lirr7ryravky8ndyhfn5avps54w0vl5z"))
    (build-system (@ (roquix build-system wasm) wasi-clang-build-system))
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (replace 'build
                 (lambda _
                   (substitute* "lib/mm_unsharp_mask/unsharp_mask.c"
                     (("extern double exp\\(\\);") "extern double exp(double);"))
                   (for-each
                    (lambda (path exports)
                      ;; Pica places the image at linear-memory address zero.
                      (apply invoke "clang" "--target=wasm32" "-ffreestanding"
                             "-fno-delete-null-pointer-checks"
                             "-nostdlib" "-O3" "-Wl,--no-entry,--import-memory,--allow-undefined,-z,stack-size=0"
                             "-o" (string-append (basename path) ".wasm")
                             (string-append path ".c")
                             (map (lambda (name) (string-append "-Wl,--export=" name)) exports)))
                    '("lib/mm_resize/convolve" "lib/mm_unsharp_mask/unsharp_mask")
                    '(("convolve" "convolveHV") ("hsv_v16" "blurMono16" "unsharp")))))
               (replace 'check
                 (lambda _
                   (invoke "node"
                           #$(local-file
                              (canonicalize-path
                               (search-path %load-path
                                 "roquix/packages/logseq/package-tests/check-pica.cjs"))))))
               (replace 'install
                 (lambda _
                   (for-each (lambda (file) (install-file file #$output))
                             '("convolve.wasm" "unsharp_mask.wasm")))))))
    (native-inputs (list node-lts))
    (home-page "https://github.com/nodeca/pica")
    (synopsis "WebAssembly image filters for Pica")
    (description "These filters implement convolution and unsharp masking for Pica.")
    (license license:expat)))

(define-public multimath-2
  (package
    (inherit pica-image-filters-wasm)
    (name "multimath")
    (version "2.0.0")
    (source (archive "https://codeload.github.com/nodeca/multimath/tar.gz/b01997481f81209cbedcc03304d5b83b182ab352"
                     "multimath-2.0.0.tar.gz"
                     "1i08z3md0s1b0kmc9w9h051pczzdydkv0hx5545sjr4x74zpw0c2"))
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (replace 'build
                 (lambda _
                   (with-directory-excursion "lib/unsharp_mask"
                     (delete-file "unsharp_mask_wasm_base64.js")
                     (substitute* "unsharp_mask.c"
                       (("extern double exp\\(\\);") "extern double exp(double);"))
                     (invoke "clang" "--target=wasm32" "-ffreestanding"
                             "-fno-delete-null-pointer-checks" "-nostdlib" "-O3"
                             "-Wl,--no-entry,--import-memory,--allow-undefined,-z,stack-size=0"
                             "-Wl,--export=hsl_l16,--export=blurMono16,--export=unsharp"
                             "-o" "unsharp_mask.wasm" "unsharp_mask.c")
                     (invoke "node" "-e"
                             "const fs=require('fs');fs.writeFileSync('unsharp_mask_wasm_base64.js','module.exports='+JSON.stringify(fs.readFileSync('unsharp_mask.wasm').toString('base64')))"))))
               (replace 'check
                 (lambda _
                   (invoke "node" "-e"
                           "const b=require('./lib/unsharp_mask/unsharp_mask_wasm_base64.js'); const w=new WebAssembly.Instance(new WebAssembly.Module(Buffer.from(b,'base64')),{env:{exp:Math.exp,memory:new WebAssembly.Memory({initial:2})}}); for(const f of ['hsl_l16','blurMono16','unsharp']) if(typeof w.exports[f]!=='function') throw Error(f)")))
               (replace 'install
                 (lambda _
                   (mkdir-p #$output)
                   (for-each (lambda (f) (copy-recursively f (string-append #$output "/" f)))
                             '("index.js" "package.json" "README.md" "LICENSE" "lib")))))))
    (home-page "https://github.com/nodeca/multimath")
    (synopsis "JavaScript and WebAssembly math routines")
    (description "MultiMath supplies math routines with JavaScript and WebAssembly implementations.")))

(define (browser-library name version source global-name prepare)
  (package
    (inherit pica-image-filters-wasm)
    (name name)
    (version version)
    (source source)
    (build-system gnu-build-system)
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (replace 'build
                 (lambda* (#:key inputs #:allow-other-keys)
                   (setenv "HOME" (getcwd))
                   (mkdir "tools")
                   (with-directory-excursion "tools"
                     (copy-file #$(local-file (search-path %load-path
                                    "roquix/packages/excalidraw/pica-package-lock.json"))
                                "package-lock.json")
                     (invoke "node" "-e" "require('fs').writeFileSync('package.json',JSON.stringify(require('./package-lock.json').packages['']))")
                     (invoke (string-append (assoc-ref inputs "bundler") "/libexec/install")))
                   (rename-file "tools/node_modules" "node_modules")
                   (#$prepare)
                   (delete-file-recursively "dist")
                   (mkdir "dist")
                   (let ((bundle (string-append "dist/" #$name)))
                     (apply invoke "node" "node_modules/browserify/bin/cmd.js" "index.js"
                             "--standalone" #$global-name "-o" (string-append bundle ".js")
                            (if (file-exists? "node_modules/pica/dist/pica.js")
                                (list "--noparse" (string-append (getcwd) "/node_modules/pica/dist/pica.js"))
                                '()))
                     (invoke "esbuild" (string-append bundle ".js") "--minify"
                             (string-append "--outfile=" bundle ".min.js"))
                     (when (file-exists? "support/rollup.config.js")
                       (invoke "esbuild" "index.js" "--bundle" "--format=esm"
                               (string-append "--outfile=" bundle ".esm.mjs"))))))
               (replace 'check
                 (lambda _
                   (invoke "node" "-e"
                           "if(typeof require('./dist/'+require('./package.json').name+'.js')!=='function')process.exit(1)")))
               (replace 'install
                 (lambda _
                   (mkdir-p #$output)
                   (for-each (lambda (f) (when (file-exists? f)
                                          (copy-recursively f (string-append #$output "/" f))))
                             '("index.js" "dist" "lib" "package.json" "README.md" "LICENSE" "CHANGELOG.md")))))))
    (native-inputs (append (node-inputs 'pica-bundler #:label "bundler")
                           (list (list "node" node-lts)
                                 (list "esbuild" (@ (roquix packages node-xyz) esbuild-0.28.2)))))
    (home-page (string-append "https://github.com/nodeca/" name))
    (synopsis "Browser image resizing library")
    (description "This library resizes images in the browser with Pica's convolution filters.")))

(define-public pica
  (browser-library
   "pica" "7.1.1" (package-source pica-image-filters-wasm) "pica"
   #~(lambda ()
       (for-each
        (lambda (dir stem)
          (let ((base (string-append "lib/" dir "/" stem)))
            (copy-file (string-append #$pica-image-filters-wasm "/" stem ".wasm")
                       (string-append base ".wasm"))
            (invoke "node" "-e"
                    "const fs=require('fs'),b=process.argv[1];fs.writeFileSync(b+'_wasm_base64.js','module.exports='+JSON.stringify(fs.readFileSync(b+'.wasm').toString('base64')))"
                    base)))
        '("mm_resize" "mm_unsharp_mask") '("convolve" "unsharp_mask")))))

(define-public image-blob-reduce
  (browser-library
   "image-blob-reduce" "3.0.1"
   (archive "https://codeload.github.com/nodeca/image-blob-reduce/tar.gz/6749ecde7d176591a65fe894fcdffe1b09d2a4d4"
            "image-blob-reduce-3.0.1.tar.gz"
            "1fpcd4603g2mvmfd92402hrlihhqqqz2fblcg9lxwafw9gvccgdy")
   "ImageBlobReduce"
   #~(lambda () (copy-recursively #$pica "node_modules/pica"))))
