(define-module (roquix packages excalidraw)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages node)
  #:use-module (roquix build-system node))

(define (archive url name hash)
  (origin (method url-fetch) (uri url) (file-name name)
          (sha256 (base32 hash))))

(define yarn-classic
  (archive "https://registry.npmjs.org/yarn/-/yarn-1.22.22.tgz"
           "yarn-1.22.22.tgz"
           "1jji9dwr886bv2ihg21vkjycdjjq039vycay6yzib4cszfbkfzf1"))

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

(define-public excalidraw-library
  (package
    (name "excalidraw-library")
    (version "0.16.1")
    (source (archive "https://codeload.github.com/excalidraw/excalidraw/tar.gz/f8b3692262e81a33cf16b727ea770b1a5ae0dd38"
                     "excalidraw-0.16.1.tar.gz"
                     "0japkjs3lzqb48gjzj8ksyff0dsw10xgq0k4rs7dz6y6cfm9sfhk"))
    (build-system gnu-build-system)
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (replace 'build
                 (lambda* (#:key inputs #:allow-other-keys)
                   (define (install label)
                     (invoke (string-append (assoc-ref inputs label) "/libexec/install")))
                   (setenv "HOME" (getcwd))
                   (mkdir "yarn")
                   (invoke "tar" "xf" #$yarn-classic "-C" "yarn" "--strip-components=1")
                   (patch-shebang "yarn/bin/yarn")
                   (setenv "PATH" (string-append (getcwd) "/yarn/bin:" (getenv "PATH")))
                   (install "root-deps")
                   (mkdir "bundler")
                   (with-directory-excursion "bundler"
                     (copy-file #$(local-file (canonicalize-path
                                   (search-path %load-path "roquix/packages/excalidraw/pica-package-lock.json")))
                                "package-lock.json")
                     (invoke "node" "-e" "require('fs').writeFileSync('package.json',JSON.stringify(require('./package-lock.json').packages['']))")
                     (install "bundler-deps"))
                   (let ((bundler (string-append (getcwd) "/bundler/node_modules/browserify/bin/cmd.js")))
                     (with-directory-excursion "node_modules/pica"
                       (delete-file-recursively "dist")
                       (mkdir "dist")
                       (for-each
                        (lambda (dir stem)
                          (let ((base (string-append "lib/" dir "/" stem)))
                            (copy-file (string-append #$pica-image-filters-wasm "/" stem ".wasm")
                                       (string-append base ".wasm"))
                            (invoke "node" "-e"
                                    "const fs=require('fs'),b=process.argv[1];fs.writeFileSync(b+'_wasm_base64.js','module.exports='+JSON.stringify(fs.readFileSync(b+'.wasm').toString('base64')))"
                                    base)))
                        '("mm_resize" "mm_unsharp_mask") '("convolve" "unsharp_mask"))
                       (invoke "node" bundler "index.js" "--standalone" "pica" "-o" "dist/pica.js")))
                   (with-directory-excursion "src/packages/excalidraw"
                     (install "library-deps")
                     (substitute* "package.json" (("0.16.0") #$version))
                     ;; The distributed ES module includes a second copy of Pica.
                     ;; The source entry imports the freshly bundled dependency.
                     (substitute* '("webpack.prod.config.js" "webpack.dev.config.js")
                       (("resolve: \\{") "resolve: { alias: { 'image-blob-reduce$': path.resolve(__dirname, '../../../node_modules/image-blob-reduce/index.js') },"))
                     (for-each
                      (lambda (env config)
                        (setenv "NODE_ENV" env)
                        (invoke "node" "node_modules/webpack-cli/bin/cli.js" "--config" config))
                      '("production" "development")
                      '("webpack.prod.config.js" "webpack.dev.config.js"))
                     (invoke "node" "node_modules/typescript/bin/tsc" "--project" "../../../tsconfig-types.json"))))
               (replace 'check
                 (lambda _
                   (invoke "node" "--check" "src/packages/excalidraw/dist/excalidraw.production.min.js")))
               (replace 'install
                 (lambda _
                   (mkdir-p #$output)
                   (with-directory-excursion "src/packages/excalidraw"
                     (for-each (lambda (file) (copy-recursively file (string-append #$output "/" file)))
                               '("dist" "types" "package.json" "README.md" "main.js"))))))))
    (native-inputs
     (append (node-inputs 'excalidraw-root-0-16 #:label "root-deps" #:lockfile "yarn.lock"
                          #:install-flags #~'("--ignore-engines"))
             (node-inputs 'excalidraw-library-0-16 #:label "library-deps" #:lockfile "yarn.lock"
                          #:install-flags #~'("--ignore-engines"))
             (node-inputs 'pica-bundler #:label "bundler-deps")
             (list (list "node" node-lts))))
    (home-page "https://github.com/excalidraw/excalidraw")
    (synopsis "Whiteboard React component")
    (description "Excalidraw provides a canvas for drawing collaborative diagrams.")
    (license license:expat)))
