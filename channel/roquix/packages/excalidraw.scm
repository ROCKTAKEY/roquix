(define-module (roquix packages excalidraw)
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

(define yarn-classic
  (archive "https://registry.npmjs.org/yarn/-/yarn-1.22.22.tgz"
           "yarn-1.22.22.tgz"
           "1jji9dwr886bv2ihg21vkjycdjjq039vycay6yzib4cszfbkfzf1"))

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
                   (invoke "python3" #$(local-file (canonicalize-path
                                        (search-path %load-path "roquix/packages/logseq/release-lock.py")))
                           "excalidraw")
                   (install "root-deps")
                   ;; tsconfig-types.json references vite/client while compiling declarations.
                   (mkdir-p "node_modules/vite")
                   (invoke "tar" "xf"
                           #$(archive "https://codeload.github.com/vitejs/vite/tar.gz/v4.4.2"
                                      "vite-4.4.2.tar.gz"
                                      "01z0b730h1s9g5ac7phcd45jpwgwc7zqr51lgkpjp3hv5iwmc7k2")
                           "-C" "node_modules/vite" "--strip-components=3"
                           "vite-4.4.2/packages/vite/client.d.ts"
                           "vite-4.4.2/packages/vite/types")
                   (with-directory-excursion "src/packages/excalidraw"
                     (install "library-deps")
                     (substitute* "package.json" (("0.16.0") #$version))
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
             (list (list "node" node-lts) (list "python" python))))
    (home-page "https://github.com/excalidraw/excalidraw")
    (synopsis "Whiteboard React component")
    (description "Excalidraw provides a canvas for drawing collaborative diagrams.")
    (license license:expat)))
