(define-module (roquix packages xterm)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix download)
  #:use-module (guix git-download)
  #:use-module (guix utils)
  #:use-module (guix build-system gnu)
  #:use-module (guix build-system cargo)
  #:use-module (roquix build-system node)
  #:use-module (roquix packages wasm)
  #:use-module (gnu packages node)
  #:use-module (gnu packages base)
  #:use-module (gnu packages web)
  #:use-module (srfi srfi-1)
  #:use-module ((guix licenses) #:prefix license:))

(define (github-source repository commit hash)
  (origin
    (method git-fetch)
    (uri (git-reference
          (url (string-append "https://github.com/" repository))
          (commit commit)))
    (file-name (git-file-name (basename repository) commit))
    (sha256 (base32 hash))))

(define xterm-wasm-parts
  (github-source "jerch/xterm-wasm-parts" "92c6434eb98c16abfcb5d0b3b339baa2a836c7ee"
                 "15madd67dj6n8rz04zskjsdihp9p3hm4ylaldlacgxbi21whj3qk"))

(define node-sixel
  (github-source "jerch/node-sixel" "35f542f8b1b9a8867fab133aea5d43cb3da6108a"
                 "1jszzpx1i07aixvy8fdz3vgbx1wkw8lv61fj2rw7q5gqz6ix4wz9"))

(define (make-xterm-addon-image version source)
  (hidden-package
   (package
     (name "xterm-addon-image")
     (version version)
     (source source)
     (build-system node-lock-build-system)
     (arguments
      (list
       #:node node
       #:phases
       #~(modify-phases %standard-phases
           (add-before 'install-node-inputs 'unpack-workspaces
             (lambda _
               (copy-recursively #$xterm-wasm-parts "node_modules/xterm-wasm-parts")
               (copy-recursively #$node-sixel "node_modules/sixel")))
           (replace 'build
             (lambda _
               (setenv "HOME" (getcwd))
               (setenv "npm_config_script_shell" (which "bash"))
               (setenv "EM_CACHE" (string-append (getcwd) "/em-cache"))
               ;; Both projects accept a preinstalled emsdk. Guix provides its
               ;; tools on PATH and the Clang binaries in a separate directory.
               (let ((sdk (string-append (getcwd) "/emsdk")))
                 (mkdir-p (string-append sdk "/upstream"))
                 (symlink #$(file-append emscripten-4 "/share/emscripten/llvm-bin")
                          (string-append sdk "/upstream/bin"))
                 (call-with-output-file (string-append sdk "/emsdk_env.sh") newline)
                 (setenv "PATH" (string-append sdk "/upstream/bin:" (getenv "PATH")))
                 (setenv "INWASM_EMSDK_PATH" sdk))
               (mkdir-p "node_modules")
               (symlink #$(file-append node-esbuild "/lib/node_modules/esbuild")
                        "node_modules/esbuild")
               (for-each
                (lambda (dir)
                  (with-directory-excursion dir
                    (for-each (lambda (file) (patch-shebang (canonicalize-path file)))
                              (find-files "node_modules/.bin" ".*"))))
                '("node_modules/xterm-wasm-parts" "node_modules/sixel"))
               (with-directory-excursion "node_modules/xterm-wasm-parts"
                 ;; Node's execSync defaults to /bin/sh for this lookup.
                 (substitute* "node_modules/inwasm/lib/config.js"
                   (("execSync\\('which bash'.*\\)\\.trim\\(\\)") (format #f "~s" (which "bash"))))
                 (invoke "npm" "run" "build"))
               (with-directory-excursion "node_modules/sixel"
                 (symlink (getenv "INWASM_EMSDK_PATH") "emsdk")
                 (for-each patch-shebang '("bin/install_emscripten.sh" "wasm/build.sh"))
                 ;; Emscripten 4 uses STACK_SIZE and has retired SUPPORT_ERRNO.
                 (substitute* "wasm/build.sh"
                   (("-s SUPPORT_ERRNO=0 .*") "")
                   (("TOTAL_STACK=") "STACK_SIZE="))
                 (invoke "npm" "run" "build-wasm")
                 (invoke "npm" "run" "tsc"))
               (invoke "node" "bin/esbuild.mjs" "--prod" "--addon=image")))
           (replace 'check
             (lambda _
               (with-directory-excursion "node_modules/xterm-wasm-parts"
                 (invoke "npm" "test"))
               (with-directory-excursion "node_modules/sixel"
                 (invoke "node" "node_modules/mocha/bin/mocha" "lib/Decoder.test.js"))))
           (replace 'install
             (lambda _
               (with-directory-excursion "addons/addon-image"
                 (install-file "lib/addon-image.mjs" (string-append #$output "/lib"))
                 (install-file "typings/addon-image.d.ts" (string-append #$output "/typings"))
                 (invoke "npm" "pkg" "set" "main=lib/addon-image.mjs"
                         #$(string-append "version=" version))
                 (install-file "package.json" #$output)))))))
     (native-inputs
      (modify-inputs (append (node-inputs 'xterm #:directory "node_modules/xterm-wasm-parts")
                             (node-inputs 'sixel #:label "node-install-sixel"
                                          #:directory "node_modules/sixel"))
        (prepend emscripten-4)))
     (synopsis "Terminal image support for omher")
     (description "This xterm.js add-on decodes images displayed in omher terminals.")
     (home-page "https://xtermjs.org/")
     (license license:expat))))

(define-public xterm-addon-image
  (make-xterm-addon-image "0.10.0-beta.333"
    (github-source "xtermjs/xterm.js" "c9cc4785d24c9fad658627d5a458350d0baf3f1d"
                     "0irs8a2sb8md3j8gdsjhfdnqj67w8szxpsy9pmqhcajd1qr6b7wm")))

(define-public xterm-addon-image-331
  (make-xterm-addon-image "0.10.0-beta.331"
    (origin
      (method url-fetch)
      (uri "https://codeload.github.com/xtermjs/xterm.js/tar.gz/08829c7eb6279dda2a9e86df901353a1a89858ca")
      (file-name "xterm-08829c7.tar.gz")
      (sha256 (base32 "1qir1pgvl3nbs52lswbjzz90pazgl6lkax1xa1kgbwg1n1jvama1")))))
