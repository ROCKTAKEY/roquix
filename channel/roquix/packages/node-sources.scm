;;; Source builds for native and WebAssembly dependencies used by Node.js packages.

(define-module (roquix packages node-sources)
  #:use-module (roquix build-system node)
  #:use-module (json)
  #:use-module (ice-9 match)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-13)
  #:use-module (guix packages)
  #:use-module (guix modules)
  #:use-module (guix utils)
  #:use-module (guix git-download)
  #:use-module (guix gexp)
  #:use-module (roquix packages typescript)
  #:use-module (roquix packages agent-browser)
  #:use-module (guix download)
  #:use-module (roquix packages source-map-wasm)
  #:use-module (roquix packages onnxruntime-node)
  #:use-module (roquix packages node-wasm)
  #:use-module (roquix packages playwright)
  #:use-module ((roquix packages wasm) #:select (photon-wasm))
  #:use-module (gnu packages rust-apps)
  #:use-module (roquix packages pdfjs)
  #:use-module (roquix packages xterm)
  #:use-module (guix build-system gnu)
  #:use-module ((guix licenses)
                #:prefix license:)
  #:use-module (gnu packages base)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages node)
  #:use-module (gnu packages version-control)
  #:use-module (gnu packages web)
  #:use-module (roquix packages node-xyz)
  #:export (pack-npm-archive archive-file))

(define* (archive-file #:key source destination)
  (list source destination))

(define (native-entry-files producer npm-name version binding engine license)
  (let ((manifest
          (scm->json-string
           `((name . ,npm-name)
             (version . ,version)
             (main . ,binding) (os . #("linux")) (cpu . #("x64"))
             (libc . #("glibc")) (license . ,license)
             ,@(if engine `((engines . ((node . ,engine)))) '())))))
    (list (archive-file #:source (plain-file "package.json" manifest)
                                 #:destination "package.json")
                   (archive-file #:source (file-append producer "/lib/" binding)
                                 #:destination binding))))

(define* (pack-npm-archive #:key producer npm-name native-entry engine license directory
                           (source (and native-entry (package-source producer)))
                           (source-directory ".")
                           (source-files (if native-entry '("README.md" "LICENSE") '()))
                           (version (and producer (version-major+minor+point
                                                   (package-version producer))))
                           (archive-name (string-append (basename npm-name) "-" version ".tgz"))
                           (files (if native-entry
                                      (native-entry-files
                                       producer npm-name version native-entry engine license)
                                      '()))
                           (built-files '()))
  (define entries
    (if directory (cons (archive-file #:source directory #:destination ".") files) files))
  (define archive-directory
    (computed-file archive-name
      (with-imported-modules (source-module-closure '((guix build utils)))
        #~(begin
            (use-modules (guix build utils))
            (setenv "PATH" (string-append #+tar "/bin:" #+gzip "/bin:" #+zstd "/bin"))
            (mkdir "package")
            #$@(if source
                   (list
                    #~(let ((root (if (file-is-directory? #+source)
                                      #+source
                                      (begin
                                        (mkdir "source")
                                        (invoke "tar" "xf" #+source "-C" "source"
                                                "--strip-components=1")
                                        "source"))))
                        (for-each
                         (lambda (entry)
                           (let* ((path (if (pair? entry) (car entry) entry))
                                  (destination (if (pair? entry) (cadr entry) entry))
                                  (target (string-append "package/" destination)))
                             (mkdir-p (dirname target))
                             (copy-recursively
                              (string-append root "/" #$source-directory "/" path)
                              target)))
                         '#$source-files)
                        ;; Match Guix store permissions for files copied from source.
                        (for-each
                         (lambda (file)
                           (chmod file (if (zero? (logand #o100 (stat:perms (lstat file))))
                                           #o444 #o555)))
                         (find-files "package" (lambda (_ stat)
                                                 (eq? 'regular (stat:type stat)))))))
                   '())
            (for-each
             (lambda (source path)
               (let ((target (if (string=? path ".") "package" (string-append "package/" path))))
                 (mkdir-p (dirname target))
                 (copy-recursively source target)))
             (list #$@(map car entries)) '#$(map cadr entries))
            (mkdir #$output)
            ;; Guix cannot discover the store references of compressed ELF files.
            ;; Keep their producers reachable when a consumer unpacks the archive.
            (call-with-output-file (string-append #$output "/references")
              (lambda (port)
                (for-each (lambda (file) (display file port) (newline port))
                          (list #$@(map car entries)))))
            (let ((archive (string-append #$output "/" #$archive-name)))
              (invoke "tar" "--sort=name" "--mtime=@1" "--owner=0" "--group=0"
                      "--numeric-owner" "-czf" archive "package"))))))
  (cons (file-append archive-directory "/" archive-name)
          (append built-files (filter-map (match-lambda
                                            ((source ".") #f)
                                            ((source _) source))
                                          entries))))

(define-public npm-uiohook-napi-1.5.5
  (pack-npm-archive
   #:archive-name "uiohook-napi-1.5.5.tgz"
   #:directory (file-append uiohook-napi-native "/npm")
   #:built-files (list (file-append uiohook-napi-native
                                   "/npm/prebuilds/linux-x64/uiohook-napi.node"))))

(define-public npm-vencord+venmic-7.2.5
  (pack-npm-archive
   #:archive-name "venmic-7.2.5.tgz"
   #:source (package-source venmic)
   #:source-files '("lib" "package.json" "LICENSE" "README.md")
   #:files (list (archive-file #:source (file-append venmic "/addon.node")
                               #:destination "prebuilds/venmic-addon-linux-x64/node-napi-v7.node"))))

(define-public npm-one-ini+wasm-0.1.1
  (let ((pkg (file-append one-ini-wasm "/pkg")))
    (pack-npm-archive #:archive-name "wasm-0.1.1.tgz"
                      #:directory pkg
                      #:built-files (list (file-append pkg "/one_ini_bg.wasm")))))

(define-public npm-betteroffice+docx-0.7.1
  (let ((directory (file-append betteroffice-wasm "/npm/docx")))
    (pack-npm-archive
     #:archive-name "docx-0.7.1.tgz"
     #:directory directory
     #:built-files (list (file-append directory "/src/wasm/generated/edit/docx_edit_bg.wasm")
                        (file-append directory "/src/wasm/generated/query/docx_query_bg.wasm")
                        (file-append directory "/src/wasm/generated/preflight/docx_preflight_bg.wasm")
                        (file-append directory "/src/wasm/generated/opc/ooxml_opc_bg.wasm")
                        (file-append directory "/src/wasm/generated/parse/docx_parse_bg.wasm")))))

(define (betteroffice-editor-directory component)
  (let ((stem (string-append component "_wasm")))
    (computed-file (string-append component "-editor")
      (with-imported-modules (source-module-closure '((guix build utils)))
        #~(begin
            (use-modules (guix build utils))
            (copy-recursively #$(file-append betteroffice-wasm "/npm/" component) #$output)
            (with-directory-excursion (string-append #$output "/src/wasm/generated")
              ;; The UI loads both editor variants through the same JS binding.
              ;; wasm-bindgen names each binary's imports after its output stem.
              (substitute* (string-append #$stem ".js")
                (("(\"[./a-z_]+_bg[.]js\"): import0," entry)
                 (string-append entry "\n        \"./" #$stem "_lean_bg.js\": import0,")))
              (for-each
               (lambda (suffix)
                 (invoke #$(file-append node "/bin/node") "--input-type=module" "-e"
                         (string-append "import {readFileSync} from 'node:fs'; import {initSync} from './"
                                        #$stem ".js'; initSync({module:readFileSync('"
                                        #$stem suffix "')});")))
               '("_bg.wasm" "_lean_bg.wasm"))))))))

(define-public npm-betteroffice+pptx-0.7.1
  (let ((directory (betteroffice-editor-directory "pptx")))
    (pack-npm-archive
     #:archive-name "pptx-0.7.1.tgz"
     #:directory directory
     #:built-files (list (file-append directory "/src/wasm/generated/pptx_wasm_bg.wasm")
                        (file-append directory "/src/wasm/generated/preflight/pptx_preflight_bg.wasm")
                        (file-append directory "/src/wasm/generated/pptx_wasm_lean_bg.wasm")
                        (file-append directory "/src/wasm/generated/metafile_svg_wasm_bg.wasm")))))

(define-public npm-betteroffice+xlsx-0.7.1
  (let ((directory (betteroffice-editor-directory "xlsx")))
    (pack-npm-archive
     #:archive-name "xlsx-0.7.1.tgz"
     #:directory directory
     #:built-files (list (file-append directory "/src/wasm/generated/xlsx_wasm_bg.wasm")
                        (file-append directory "/src/wasm/generated/preflight/xlsx_preflight_bg.wasm")
                        (file-append directory "/src/wasm/generated/xlsx_wasm_lean_bg.wasm")))))

(define-public npm-playwright-core-1.64.1
  (cons (file-append playwright-core-dist "/playwright-core-1.64.1.tgz")
        (list (file-append playwright-webp-wasm "/webp_codec.wasm")
              (file-append playwright-webp-wasm "/webp_codec.js"))))

(define-public npm-vscode-oniguruma-2.0.1
  (pack-npm-archive
   #:archive-name "vscode-oniguruma-2.0.1.tgz"
   #:directory vscode-oniguruma
   #:built-files (list (file-append vscode-oniguruma "/release/onig.wasm"))))

(define-public npm-esbuild+linux-x64-0.28.2
  (pack-npm-archive
   #:archive-name "linux-x64-0.28.2.tgz"
   #:source (origin (inherit (package-source esbuild-0.28.2)) (snippet #f))
   #:source-directory "npm/@esbuild/linux-x64"
   #:source-files '("package.json" "README.md")
   #:files (list (archive-file #:source (file-append esbuild-0.28.2 "/bin/esbuild")
                               #:destination "bin/esbuild"))))

(define-public npm-vencord+game-detection-0.1.0-alpha.1
  (pack-npm-archive
   #:archive-name "game-detection-0.1.0-alpha.1.tgz"
   #:source (package-source game-detection-native)
   #:source-files '("LICENCE" "index.js" "index.d.ts" "package.json" "README.md")
   #:files (list (archive-file #:source (file-append game-detection-native "/addon.node")
                               #:destination "prebuilds/linux-x64/rpc_native.node"))))

(define-public npm-rollup-4.63.1
  (cons (file-append rollup-dist "/rollup-4.63.1.tgz")
        (list (file-append rollup-native-4.63 "/lib/rollup.linux-x64-gnu.node"))))

(define-public npm-agent-browser+cli-linux-x64-gnu-0.43.0
  (pack-npm-archive
   #:archive-name "cli-linux-x64-gnu-0.43.0.tgz"
   #:files (list (archive-file #:source (plain-file "package.json"
                                     "{\"name\":\"@agent-browser/cli-linux-x64-gnu\",\"version\":\"0.43.0\",\"os\":[\"linux\"],\"cpu\":[\"x64\"]}")
                               #:destination "package.json")
                 (archive-file #:source (file-append agent-browser-cli "/bin/agent-browser")
                               #:destination "bin/agent-browser"))))

(define-public npm-typescript+typescript-linux-x64-7.0.2
  (pack-npm-archive
   #:archive-name "typescript-linux-x64-7.0.2.tgz"
   #:source (package-source typescript-native)
   #:source-files '(("internal/bundled/libs" "lib"))
   #:files (list (archive-file #:source (plain-file "package.json"
                                     "{\"name\":\"@typescript/typescript-linux-x64\",\"version\":\"7.0.2\",\"os\":[\"linux\"],\"cpu\":[\"x64\"]}")
                               #:destination "package.json")
                 (archive-file #:source (file-append typescript-native "/bin/tsgo")
                               #:destination "lib/tsc"))))

(define-public npm-rollup+rollup-linux-x64-gnu-4.67.5
  (pack-npm-archive #:producer rollup-native-4.67.5
                    #:npm-name "@rollup/rollup-linux-x64-gnu"
                    #:native-entry "rollup.linux-x64-gnu.node"
                    #:license "MIT"))

(define-public npm-rollup+rollup-linux-x64-gnu-4.68.0
  (pack-npm-archive #:producer rollup-native-4.68
                    #:npm-name "@rollup/rollup-linux-x64-gnu"
                    #:native-entry "rollup.linux-x64-gnu.node"
                    #:license "MIT"))

(define-public npm-rollup+rollup-linux-x64-gnu-4.62.5
  (pack-npm-archive #:producer rollup-bootstrap-native
                    #:npm-name "@rollup/rollup-linux-x64-gnu"
                    #:native-entry "rollup.linux-x64-gnu.node"
                    #:license "MIT"))

(define-public npm-rolldown+binding-linux-x64-gnu-1.0.1
  (pack-npm-archive #:producer rolldown-native-1.0.1
                    #:npm-name "@rolldown/binding-linux-x64-gnu"
                    #:native-entry "rolldown-binding.linux-x64-gnu.node"
                    #:license "MIT"))

(define-public npm-oxc-parser+binding-linux-x64-gnu-0.127.0
  (pack-npm-archive #:producer oxc-parser-native-0.127.0
                    #:npm-name "@oxc-parser/binding-linux-x64-gnu"
                    #:native-entry "parser.linux-x64-gnu.node"
                    #:license "MIT"))

(define-public npm-oxc-resolver+binding-linux-x64-gnu-11.19.1
  (pack-npm-archive #:producer oxc-resolver-native-11.19.1
                    #:npm-name "@oxc-resolver/binding-linux-x64-gnu"
                    #:native-entry "resolver.linux-x64-gnu.node"
                    #:license "MIT"))

(define-public npm-rolldown+binding-linux-x64-gnu-1.1.3
  (pack-npm-archive #:producer rolldown-native-1.1.3
                    #:npm-name "@rolldown/binding-linux-x64-gnu"
                    #:native-entry "rolldown-binding.linux-x64-gnu.node"
                    #:engine "^20.19.0 || >=22.12.0"
                    #:license "MIT"))

(define-public npm-tootallnate+quickjs-emscripten-0.23.0
  (pack-npm-archive
   #:archive-name "quickjs-emscripten-0.23.0.tgz"
   #:directory (file-append quickjs-emscripten-wasm "/npm")
   #:built-files (list (file-append quickjs-emscripten-wasm
                                   "/npm/dist/generated/emscripten-module.WASM_RELEASE_SYNC.js"))))

(define-public npm-koromix+koffi-linux-x64-3.3.6
  (pack-npm-archive
   #:archive-name "koffi-linux-x64-3.3.6.tgz"
   #:directory koffi-linux-x64-3.3.6
   #:built-files (list (file-append koffi-linux-x64-3.3.6 "/linux_x64/koffi.node"))))

(define-public npm-koromix+koffi-linux-x64-3.3.8
  (pack-npm-archive
   #:archive-name "koffi-linux-x64-3.3.8.tgz"
   #:directory koffi-linux-x64-3.3.8
   #:built-files (list (file-append koffi-linux-x64-3.3.8 "/linux_x64/koffi.node"))))

(define-public npm-undici-7.24.8
  (list (file-append undici-source-archive "/undici-7.24.8.tgz")))

(define-public npm-xterm+addon-image-0.10.0-beta.331
  (pack-npm-archive
   #:archive-name "addon-image-0.10.0-beta.331.tgz"
   #:directory xterm-addon-image-331
   #:built-files (list (file-append xterm-addon-image-331 "/lib/addon-image.mjs"))))

(define-public npm-xterm+addon-image-0.10.0-beta.333
  (pack-npm-archive
   #:archive-name "addon-image-0.10.0-beta.333.tgz"
   #:directory xterm-addon-image
   #:built-files (list (file-append xterm-addon-image "/lib/addon-image.mjs"))))

(define-public npm-yoga-layout-3.2.1
  (pack-npm-archive
   #:archive-name "yoga-layout-3.2.1.tgz"
   #:directory (file-append yoga-wasm "/npm")
   #:built-files (list (file-append yoga-wasm
                                   "/npm/dist/binaries/yoga-wasm-base64-esm.js"))))

(define (esbuild-linux-archive package version)
  (pack-npm-archive
   #:archive-name (string-append "linux-x64-" version ".tgz")
   #:source (origin (inherit (package-source package)) (snippet #f))
   #:source-directory "npm/@esbuild/linux-x64"
   #:source-files '("package.json" "README.md")
   #:files (list (archive-file #:source (file-append package "/bin/esbuild")
                               #:destination "bin/esbuild"))))

(define-public npm-esbuild-linux-64-0.15.14
  (pack-npm-archive
   #:archive-name "esbuild-linux-64-0.15.14.tgz"
   #:source (origin (inherit (package-source esbuild-0.15.14)) (snippet #f))
   #:source-directory "npm/esbuild-linux-64"
   #:source-files '("package.json" "README.md")
   #:files (list (archive-file #:source (file-append esbuild-0.15.14 "/bin/esbuild")
                               #:destination "bin/esbuild"))))

(define-public npm-esbuild+linux-x64-0.18.20
  (esbuild-linux-archive esbuild-0.18.20 "0.18.20"))

(define-public npm-esbuild+linux-x64-0.25.12
  (esbuild-linux-archive esbuild-0.25.12 "0.25.12"))

(define-public npm-esbuild+linux-x64-0.27.3
  (esbuild-linux-archive esbuild-0.27.3 "0.27.3"))

(define-public npm-esbuild+linux-x64-0.28.1
  (esbuild-linux-archive esbuild-0.28.1 "0.28.1"))

(define-public npm-rolldown+binding-linux-x64-gnu-1.2.13
  (pack-npm-archive #:producer rolldown-native-1.2.13
                    #:npm-name "@rolldown/binding-linux-x64-gnu"
                    #:native-entry "rolldown-binding.linux-x64-gnu.node"
                    #:engine "^20.19.0 || >=22.12.0"
                    #:license "MIT"))

(define-public npm-rolldown+binding-linux-x64-gnu-1.2.16
  (pack-npm-archive #:producer rolldown-native-1.2.16
                    #:npm-name "@rolldown/binding-linux-x64-gnu"
                    #:native-entry "rolldown-binding.linux-x64-gnu.node"
                    #:engine "^20.19.0 || >=22.12.0"
                    #:license "MIT"))

(define-public npm-tailwindcss+oxide-linux-x64-gnu-4.3.0
  (pack-npm-archive #:producer tailwindcss-oxide-4.3.0
                    #:npm-name "@tailwindcss/oxide-linux-x64-gnu"
                    #:native-entry "tailwindcss-oxide.linux-x64-gnu.node"
                    #:engine ">= 20"
                    #:license "MIT"))

(define-public npm-tailwindcss+oxide-linux-x64-gnu-4.3.3
  (pack-npm-archive #:producer tailwindcss-oxide
                    #:npm-name "@tailwindcss/oxide-linux-x64-gnu"
                    #:native-entry "tailwindcss-oxide.linux-x64-gnu.node"
                    #:engine ">= 20"
                    #:license "MIT"))

(define-public npm-tailwindcss+oxide-linux-x64-gnu-4.2.2
  (pack-npm-archive #:producer tailwindcss-oxide-4.2.2
                    #:npm-name "@tailwindcss/oxide-linux-x64-gnu"
                    #:native-entry "tailwindcss-oxide.linux-x64-gnu.node"
                    #:engine ">= 20"
                    #:license "MIT"))

(define-public npm-tailwindcss+oxide-linux-x64-gnu-4.3.5
  (pack-npm-archive #:producer tailwindcss-oxide-4.3.5
                    #:npm-name "@tailwindcss/oxide-linux-x64-gnu"
                    #:native-entry "tailwindcss-oxide.linux-x64-gnu.node"
                    #:engine ">= 20"
                    #:license "MIT"))

(define-public npm-lightningcss-linux-x64-gnu-1.30.1
  (pack-npm-archive #:producer lightningcss-native-1.30
                    #:npm-name "lightningcss-linux-x64-gnu"
                    #:native-entry "lightningcss.linux-x64-gnu.node"
                    #:engine ">= 12.0.0"
                    #:license "MPL-2.0"))

(define-public npm-lightningcss-linux-x64-gnu-1.32.0
  (pack-npm-archive #:producer lightningcss-native-1.32
                    #:npm-name "lightningcss-linux-x64-gnu"
                    #:native-entry "lightningcss.linux-x64-gnu.node"
                    #:engine ">= 12.0.0"
                    #:license "MPL-2.0"))

(define-public npm-lightningcss-linux-x64-gnu-1.33.0
  (pack-npm-archive #:producer lightningcss-native
                    #:npm-name "lightningcss-linux-x64-gnu"
                    #:native-entry "lightningcss.linux-x64-gnu.node"
                    #:engine ">= 12.0.0"
                    #:license "MPL-2.0"))

(define-public npm-ff-labs+fff-bin-linux-x64-gnu-0.11.0
  (pack-npm-archive #:producer fff-native
                    #:npm-name "@ff-labs/fff-bin-linux-x64-gnu"
                    #:native-entry "libfff_c.so"
                    #:license "MIT"))

(define-public npm-napi-rs+keyring-linux-x64-gnu-1.3.0
  (pack-npm-archive #:producer napi-rs-keyring-native
                    #:npm-name "@napi-rs/keyring-linux-x64-gnu"
                    #:native-entry "keyring.linux-x64-gnu.node"
                    #:engine ">= 10"
                    #:license "MIT"))

(define-public npm-oxc-transform-react+binding-linux-x64-gnu-0.152.0
  (pack-npm-archive #:producer oxc-transform-react-native
                    #:npm-name "@oxc-transform-react/binding-linux-x64-gnu"
                    #:native-entry "transform-react.linux-x64-gnu.node"
                    #:engine "^20.19.0 || >=22.12.0"
                    #:license "MIT"))

(define-public npm-oxc-transform-react+binding-linux-x64-gnu-0.156.0
  (pack-npm-archive #:producer oxc-transform-react-native-0.156
                    #:npm-name "@oxc-transform-react/binding-linux-x64-gnu"
                    #:native-entry "transform-react.linux-x64-gnu.node"
                    #:engine "^20.19.0 || >=22.12.0"
                    #:license "MIT"))

(define-public npm-oxc-transform-react+binding-linux-x64-gnu-0.164.0
  (pack-npm-archive #:producer oxc-transform-react-native-0.164
                    #:npm-name "@oxc-transform-react/binding-linux-x64-gnu"
                    #:native-entry "transform-react.linux-x64-gnu.node"
                    #:engine "^20.19.0 || >=22.12.0"
                    #:license "MIT"))

(define-public npm-yuuang+ffi-rs-linux-x64-gnu-1.3.7
  (pack-npm-archive #:producer node-ffi-rs-native
                    #:npm-name "@yuuang/ffi-rs-linux-x64-gnu"
                    #:native-entry "ffi-rs.linux-x64-gnu.node"
                    #:engine ">= 12"
                    #:license "MIT"))

(define-public npm-voidzero-dev+vite-plus-linux-x64-gnu-1.9.0
  (pack-npm-archive #:producer vite-plus-native
                    #:npm-name "@voidzero-dev/vite-plus-linux-x64-gnu"
                    #:native-entry "vite-plus.linux-x64-gnu.node"
                    #:engine ">=20.0.0"
                    #:license "MIT"))

(define-public npm-crowecawcaw+xa11y-linux-x64-gnu-0.15.4
  (pack-npm-archive #:producer xa11y-native
                    #:npm-name "@crowecawcaw/xa11y-linux-x64-gnu"
                    #:native-entry "xa11y.linux-x64-gnu.node"
                    #:engine ">=18"
                    #:license "MIT"))

(define-public npm-sql.js-1.15.0
  (pack-npm-archive
   #:archive-name "sql.js-1.15.0.tgz"
   #:source (package-source sql-js-wasm)
   #:source-files '("package.json" "README.md" "LICENSE" "AUTHORS" "logo.svg"
                   "CONTRIBUTING.md" "documentation_index.md" ".nojekyll"
                   ".jsdoc.config.json" "eslint.config.cjs"
                   ".devcontainer/Dockerfile" ".devcontainer/devcontainer.json")
   #:files (list (archive-file #:source sql-js-wasm
                               #:destination "dist"))
   #:built-files (map (lambda (file) (file-append sql-js-wasm file))
                     '("/sql-wasm.wasm" "/sql-wasm-browser.wasm"))))

(define-public npm-pdfjs-dist-6.4.299
  (pack-npm-archive
   #:archive-name "pdfjs-dist-6.4.299.tgz"
   #:directory pdfjs-wasm
   #:built-files (map (lambda (file) (file-append pdfjs-wasm "/wasm/" file))
                                      '("jbig2.wasm" "openjpeg.wasm" "qcms_bg.wasm"
                                        "quickjs-eval.wasm" "quickjs-eval.js"
                                        "openjpeg_nowasm_fallback.js" "jbig2_nowasm_fallback.js"))))

(define-public npm-parcel+watcher-2.5.6
  (pack-npm-archive
   #:archive-name "watcher-2.5.6.tgz"
   #:source (package-source parcel-watcher-native)
   #:source-files '("index.js" "index.js.flow" "index.d.ts"
                   "wrapper.js" "package.json" "README.md"
                   "LICENSE" "src" "scripts/build-from-source.js"
                   "binding.gyp")
   #:files (list (archive-file #:source (file-append parcel-watcher-native "/addon.node")
                               #:destination "build/Release/watcher.node"))))

(define-public npm-koffi-3.1.1
  (pack-npm-archive
   #:archive-name "koffi-3.1.1.tgz"
   #:directory koffi-3.1.1
   #:built-files (list (file-append koffi-3.1.1 "/build/koffi/linux_x64/koffi.node"))))

(define-public npm-onnxruntime-node-1.31.1
  (pack-npm-archive
   #:producer onnxruntime-node
   #:npm-name "onnxruntime-node"
   #:source (origin
              (method url-fetch)
              (uri "https://registry.npmjs.org/onnxruntime-node/-/onnxruntime-node-1.31.1.tgz")
              (sha256 (base32 "08idxz7miszdjj3l2dbp6kalskxsq2f91bvlpi5634ms3cmxx8yp")))
   #:source-files '("package.json" "dist" "lib" "script" "README.md")
   #:files (list (archive-file
                  #:source (file-append onnxruntime-node "/lib/onnxruntime_binding.node")
                  #:destination "bin/napi-v6/linux/x64/onnxruntime_binding.node"))))

(define (transcribe-cpp-linux-archive transcribe-cpp)
  (let ((libraries '("libtranscribe.so" "libggml.so" "libggml-base.so"
                     "libggml-cpu.so" "libggml-vulkan.so")))
    (pack-npm-archive
     #:producer transcribe-cpp
     #:npm-name "@transcribe-cpp/linux-x64-cpu-vulkan"
     #:source (package-source transcribe-cpp)
     #:source-files '(("LICENSE" "licenses/LICENSE")
                      ("ggml/LICENSE" "licenses/LICENSE.ggml")
                      ("src/third_party/miniz/LICENSE" "licenses/LICENSE.miniz")
                      ("src/third_party/silero_vad/LICENSE" "licenses/LICENSE.silero_vad"))
     #:directory (file-append transcribe-cpp "/_native")
     #:files (list (archive-file
                    #:source (plain-file "package.json"
                              (scm->json-string
                               `((name . "@transcribe-cpp/linux-x64-cpu-vulkan")
                                 (version . ,(package-version transcribe-cpp))
                                 (os . #("linux")) (cpu . #("x64")) (license . "MIT"))))
                    #:destination "package.json"))
     #:built-files (map (lambda (name) (file-append transcribe-cpp "/_native/" name))
                        libraries))))

(define-public npm-transcribe-cpp+linux-x64-cpu-vulkan-0.4.1
  (transcribe-cpp-linux-archive transcribe-cpp))

(define-public npm-transcribe-cpp+linux-x64-cpu-vulkan-0.6.0
  (transcribe-cpp-linux-archive transcribe-cpp-0.6))

(define-public npm-source-map-0.8.0-beta.0
  (pack-npm-archive
   #:npm-name "source-map" #:version "0.8.0-beta.0"
   #:source (origin
              (method url-fetch)
              (uri "https://registry.npmjs.org/source-map/-/source-map-0.8.0-beta.0.tgz")
              (sha256 (base32 "15bjn4shwrhzkp3rjzlca23rm5wknb44bg808qggjaimjjgql8jr")))
   #:source-files
   '("package.json" "LICENSE" "CHANGELOG.md" "README.md" "source-map.js"
     "source-map.d.ts" "lib/array-set.js" "lib/base64-vlq.js" "lib/base64.js"
     "lib/binary-search.js" "lib/mapping-list.js" "lib/read-wasm-browser.js"
     "lib/read-wasm.js" "lib/source-map-consumer.js" "lib/source-map-generator.js"
     "lib/source-node.js" "lib/url-browser.js" "lib/url.js" "lib/util.js" "lib/wasm.js")
   #:files (list (archive-file #:source (file-append source-map-mappings-wasm "/mappings.wasm")
                               #:destination "lib/mappings.wasm"))))

(define-public npm-parcel+source-map-2.1.1
  (pack-npm-archive
   #:npm-name "@parcel/source-map" #:version "2.1.1"
   #:source (origin
              (method url-fetch)
              (uri "https://registry.npmjs.org/@parcel/source-map/-/source-map-2.1.1.tgz")
              (sha256 (base32 "1ymblmn4646lvr7g8sbv6fymy1h0j55svxy8iiwr3w8r7xp4ndnc")))
   #:source-files '("dist" "package.json" "README.md" "index.d.ts"
                    "parcel_sourcemap_node/index.js"
                    "parcel_sourcemap_wasm/dist-node/package.json"
                    "parcel_sourcemap_wasm/dist-web/package.json")
   #:files (cons (archive-file #:source (file-append logseq-sourcemap-bindings "/lib/index.linux-x64-gnu.node")
                               #:destination "parcel_sourcemap_node/artifacts/index.linux-x64-gnu.node")
                 (append-map
                   (lambda (dir)
                     (map (lambda (file)
                            (let ((path (string-append dir "/" file)))
                              (archive-file #:source (file-append parcel-sourcemap-wasm "/" path)
                                            #:destination (string-append "parcel_sourcemap_wasm/" path))))
                          '("parcel_sourcemap_wasm.js" "parcel_sourcemap_wasm_bg.wasm")))
                   '("dist-node" "dist-web")))))

(define-public npm-logseq+rsapi-linux-x64-gnu-0.0.92
  (pack-npm-archive #:producer logseq-rsapi-native
                    #:npm-name "@logseq/rsapi-linux-x64-gnu"
                    #:native-entry "rsapi.linux-x64-gnu.node"
                    #:source-files '("LICENSE")
                    #:license "AGPL-3.0"))

(define-public npm-parcel+fs-search-2.8.3
  (pack-npm-archive
   #:npm-name "@parcel/fs-search" #:version "2.8.3"
   #:source (origin (method url-fetch)
                    (uri "https://registry.npmjs.org/@parcel/fs-search/-/fs-search-2.8.3.tgz")
                    (sha256 (base32 "0mikw65ikzqc1i03ap2c52vd01dj3gcfrzmp84iwqccry27wcqk2")))
   #:source-files '("LICENSE" "index.js" "package.json")
   #:files (list (archive-file #:source (file-append logseq-parcel-bindings "/lib/fs-search.linux-x64-gnu.node")
                               #:destination "fs-search.linux-x64-gnu.node"))))

(define-public npm-parcel+hash-2.8.3
  (pack-npm-archive
   #:npm-name "@parcel/hash" #:version "2.8.3"
   #:source (origin (method url-fetch)
                    (uri "https://registry.npmjs.org/@parcel/hash/-/hash-2.8.3.tgz")
                    (sha256 (base32 "01ifgfb34ggckihrisbq5c8f3fcsgn1szjkx2p3kfbr72m66xz3d")))
   #:source-files '("LICENSE" "index.js.flow" "browser.js" "index.js" "package.json")
   #:files (list (archive-file #:source (file-append logseq-parcel-bindings "/lib/parcel-hash.linux-x64-gnu.node")
                               #:destination "parcel-hash.linux-x64-gnu.node"))))

(define-public npm-parcel+optimizer-image-2.8.3
  (pack-npm-archive
   #:npm-name "@parcel/optimizer-image" #:version "2.8.3"
   #:source (origin (method url-fetch)
                    (uri "https://registry.npmjs.org/@parcel/optimizer-image/-/optimizer-image-2.8.3.tgz")
                    (sha256 (base32 "0k3j0k09ilqiakwyf99dlkkqlysm1axv0whz56vcicwgrkypwwzs")))
   #:source-files '("LICENSE" "lib/ImageOptimizer.js" "lib/loadNative.js" "native.js" "package.json")
   #:files (list (archive-file #:source (file-append logseq-parcel-bindings "/lib/parcel-image.linux-x64-gnu.node")
                               #:destination "parcel-image.linux-x64-gnu.node"))))

(define-public npm-parcel+transformer-js-2.8.3
  (pack-npm-archive
   #:npm-name "@parcel/transformer-js" #:version "2.8.3"
   #:source (origin (method url-fetch)
                    (uri "https://registry.npmjs.org/@parcel/transformer-js/-/transformer-js-2.8.3.tgz")
                    (sha256 (base32 "1x1bqimgmca1hm6g8xm0m95358ijrl23mv190fw02idijshbrj63")))
   #:source-files '("LICENSE" "lib/esmodule-helpers.js" "src/esmodule-helpers.js" "lib/JSTransformer.js" "src/JSTransformer.js" "lib/loadNative.js" "src/loadNative.js" "native-browser.js" "native.js" "package.json")
   #:files (list (archive-file #:source (file-append logseq-parcel-bindings "/lib/parcel-swc.linux-x64-gnu.node")
                               #:destination "parcel-swc.linux-x64-gnu.node"))))

(define-public npm-lightningcss-linux-x64-gnu-1.19.0
  (pack-npm-archive
   #:npm-name "lightningcss-linux-x64-gnu" #:version "1.19.0"
   #:source (origin (method url-fetch)
                    (uri "https://registry.npmjs.org/lightningcss-linux-x64-gnu/-/lightningcss-linux-x64-gnu-1.19.0.tgz")
                    (sha256 (base32 "0ilqy9l2jpl07nmyyn4j0pnihs33kszbazf2asp18612jmjj88fs")))
   #:source-files '("LICENSE" "package.json" "README.md")
   #:files (list (archive-file #:source (file-append logseq-lightningcss-bindings "/lib/lightningcss.linux-x64-gnu.node")
                               #:destination "lightningcss.linux-x64-gnu.node"))))

(define-public npm-swc+core-linux-x64-gnu-1.3.102
  (pack-npm-archive
   #:npm-name "@swc/core-linux-x64-gnu" #:version "1.3.102"
   #:source (origin (method url-fetch)
                    (uri "https://registry.npmjs.org/@swc/core-linux-x64-gnu/-/core-linux-x64-gnu-1.3.102.tgz")
                    (sha256 (base32 "12hrvgw4rm4ri13qjmkjkg4y139kpl9d7cd1wblgvz9fk1pvm168")))
   #:source-files '("package.json" "README.md")
   #:files (list (archive-file #:source (file-append logseq-swc-bindings "/lib/swc.linux-x64-gnu.node")
                               #:destination "swc.linux-x64-gnu.node"))))

(define-public npm-excalidraw+excalidraw-0.16.1
  (pack-npm-archive #:npm-name "@excalidraw/excalidraw" #:version "0.16.1"
                    #:directory (@ (roquix packages excalidraw) excalidraw-library)))

(define-public npm-pdfjs-dist-4.2.67
  (pack-npm-archive #:npm-name "pdfjs-dist" #:version "4.2.67"
                    #:directory pdfjs-dist-4.2))

(define-public npm-es-module-lexer-2.3.2
  (pack-npm-archive
   #:npm-name "es-module-lexer" #:version "2.3.2"
   #:source (@ (roquix packages npm-origins) npm-es-module-lexer@2.3.2)
   #:source-files '("package.json" "LICENSE" "README.md" "lexer.js" "types"
                    "dist/lexer.asm.js" "dist/lexer.minimal.asm.js")
   #:files (map (lambda (name)
                  (archive-file #:source (file-append es-module-lexer-readers "/" name)
                                #:destination (string-append "dist/" name)))
                '("lexer.js" "lexer.cjs" "lexer.minimal.js" "lexer.minimal.cjs"))))

(define-public npm-es-module-lexer-0.9.3
  (pack-npm-archive #:npm-name "es-module-lexer" #:version "0.9.3"
                    #:directory (es-module-lexer-release "0.9.3"
                                "1017gxssifbnqs63v7iga9473q667ppsyvs085xazaynkm3mq3ij")))

(define-public npm-es-module-lexer-1.2.1
  (pack-npm-archive #:npm-name "es-module-lexer" #:version "1.2.1"
                    #:directory (es-module-lexer-release "1.2.1"
                                "1v6653v95sabwgz5xqbn8nbr9x8zrz9pvs261b0mnjg28rh96nda")))

(define-public npm-es-module-lexer-1.3.0
  (pack-npm-archive #:npm-name "es-module-lexer" #:version "1.3.0"
                    #:directory (es-module-lexer-release "1.3.0"
                                "1m9zaaf97givigjlhja2jn4wxsplbs6anmyc2cjg1lp4v9pdfwf4")))

(define-public npm-es-module-lexer-1.7.0
  (pack-npm-archive #:npm-name "es-module-lexer" #:version "1.7.0"
                    #:directory (es-module-lexer-release "1.7.0"
                                "0maaqrhykpsc7bhvrw7a4n8gyypz08sz9smxij22pvpp8s8pmiap")))

(define (webpack-archive version hash)
  (let ((source (origin
                  (method url-fetch)
                  (uri (string-append "https://codeload.github.com/webpack/webpack/tar.gz/v" version))
                  (file-name (string-append "webpack-" version ".tar.gz"))
                  (sha256 (base32 hash)))))
    (pack-npm-archive
     #:npm-name "webpack" #:version version
     #:directory
     (computed-file (string-append "webpack-" version)
       (with-imported-modules (source-module-closure '((guix build utils)))
         #~(begin
             (use-modules (guix build utils))
             (define unpack #$unpack-node-archive)
             (setenv "PATH" (string-append #$tar "/bin:" #$gzip "/bin"))
             (unpack #$source "webpack")
             (with-directory-excursion "webpack"
               (invoke #$(file-append (@ (gnu packages python) python) "/bin/python3")
                       #$(local-file (canonicalize-path (search-path %load-path
                                      "roquix/packages/logseq/build-webpack-hashes.py")))
                       #$(file-append (@ (gnu packages llvm) clang-22) "/bin/clang++")
                       #$(file-append (@ (gnu packages llvm) lld-22) "/bin/wasm-ld"))
               (invoke #$(file-append node "/bin/node") "-e"
                       "const fs=require('fs'),p=require('./package.json');p.version=process.argv[1];fs.writeFileSync('package.json',JSON.stringify(p))"
                       #$version)
               (invoke #$(file-append node "/bin/node") "-e"
                       "for(const [name,expected] of [['md4','a448017aaf21d8525fc10ae87aa6729d'],['xxhash64','44bc2cf5ad770999']]){const h=require('./lib/util/hash/'+name)();if(h.update('abc').digest('hex')!==expected)throw Error(name)}")
               (mkdir #$output)
               (for-each
                (lambda (file)
                  (copy-recursively file (string-append #$output "/" file)))
                '("lib" "bin" "hot" "schemas" "LICENSE" "README.md" "SECURITY.md"
                  "module.d.ts" "types.d.ts" "package.json")))))))))


(define-public npm-webpack-5.76.0
  (webpack-archive "5.76.0" "1awmybnc41vyz8kyvwwj3i87iz06iyjzz7ja2y6a5s1vas24gb6x"))

(define-public npm-webpack-5.88.2
  (webpack-archive "5.88.2" "04qd7v4nsm5880l24rm5jswip71y7q44rppkm6f1pg9rmrvl2rh9"))

(define-public npm-webpack-5.91.0
  (webpack-archive "5.91.0" "0w2jb57xi9zc4ma9kv6ywk6gbl9lhpr16mhvf30f52v7hw51mhm5"))

(define-public npm-webpack-5.102.1
  (webpack-archive "5.102.1" "1iv12fxpy3rfif6qhha3190l93fyr2wa0il0qxhv6wx40c2k75rs"))

(define-public npm-multimath-2.0.0
  (pack-npm-archive #:npm-name "multimath" #:version "2.0.0"
                    #:directory (@ (roquix packages pica) multimath-2)))

(define-public npm-loader-utils-2.0.4
  (pack-npm-archive
   #:npm-name "loader-utils" #:version "2.0.4"
   #:directory
   (computed-file "loader-utils-2.0.4"
     (with-imported-modules (source-module-closure '((guix build utils)))
       #~(begin
           (use-modules (guix build utils))
           (setenv "PATH" (string-append #$tar "/bin:" #$gzip "/bin"))
           (#$unpack-node-archive
            #$(origin (method url-fetch)
                      (uri "https://codeload.github.com/webpack/loader-utils/tar.gz/6688b5028106f144ee9f543bebc8e6a87b57829f")
                      (file-name "loader-utils-2.0.4.tar.gz")
                      (sha256 (base32 "1jpb0d8942kc5lzh8lmdcfgp25xwqhnrhcbcqd0j8aal9cdimqn2")))
            "source")
           (#$unpack-node-archive #$(car npm-webpack-5.76.0) "webpack")
           (mkdir #$output)
           (with-directory-excursion "source"
             (for-each (lambda (file) (copy-recursively file (string-append #$output "/" file)))
                       '("package.json" "README.md" "LICENSE" "lib")))
           (for-each (lambda (file)
                       (copy-recursively (string-append "webpack/lib/util/hash/" file)
                                         (string-append #$output "/lib/hash/" file)))
                     '("md4.js" "wasm-hash.js"))
           (with-directory-excursion #$output
             (invoke #$(file-append node "/bin/node") "-e"
                     "const h=require('./lib/hash/md4')(); if(h.update('abc').digest('hex')!=='a448017aaf21d8525fc10ae87aa6729d')throw Error('md4')")))))))

(define-public npm-pica-7.1.1
  (pack-npm-archive #:npm-name "pica" #:version "7.1.1"
                    #:directory (@ (roquix packages pica) pica)))

(define-public npm-image-blob-reduce-3.0.1
  (pack-npm-archive #:npm-name "image-blob-reduce" #:version "3.0.1"
                    #:directory (@ (roquix packages pica) image-blob-reduce)))

(define-public npm-import-meta-loader-1.1.0
  (pack-npm-archive
   #:npm-name "import-meta-loader" #:version "1.1.0"
   #:directory
   (package
     (name "import-meta-loader")
     (version "1.1.0")
     (source (origin
               (method url-fetch)
               (uri "https://codeload.github.com/xiaolin-zero/import-meta-loader/tar.gz/5f98659263c9f60e5239c7a0622e42775aa76431")
               (file-name "import-meta-loader-1.1.0.tar.gz")
               (sha256 (base32 "0d28h4qqhk9lq66cdwvgkww7xqyndyjyiqhq48wm06pf5c4s861r"))))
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
                      (copy-file #$(local-file (canonicalize-path (search-path %load-path
                                    "roquix/packages/excalidraw/import-meta-package-lock.json")))
                                 "package-lock.json")
                      (invoke "node" "-e" "require('fs').writeFileSync('package.json',JSON.stringify(require('./package-lock.json').packages['']))")
                      (invoke (string-append (assoc-ref inputs "deps") "/libexec/install")))
                    (rename-file "tools/node_modules" "node_modules")
                    (invoke "esbuild" "src/index.ts" "--bundle" "--platform=node"
                            "--format=cjs" "--packages=external" "--outfile=dist/index.js")
                    (call-with-output-file "dist/index.mjs"
                      (lambda (port)
                        (display "import api from './index.js';export const {expandVueEnv,moveHtmlTemplate}=api;export default api.default;" port)))
                    (invoke "node" "-e"
                            "const fs=require('fs'),p=require('./package.json');p.types='src/index.ts';fs.writeFileSync('package.json',JSON.stringify(p))")))
                (replace 'check
                  (lambda _
                    (invoke "node" "-e" "const loader=require('.').default;const result=loader.call({getOptions:()=>({}),resourcePath:'index.js',resourceQuery:'',rootContext:process.cwd()},'const v=import.meta.env.MODE');if(!result.includes('NODE_ENV'))throw Error(result)")))
                (replace 'install
                  (lambda _
                    (mkdir-p #$output)
                    (for-each (lambda (f) (copy-recursively f (string-append #$output "/" f)))
                              '("node_modules" "src" "dist" "package.json" "LICENSE" "README.md")))))))
     (native-inputs (append (node-inputs 'import-meta-loader #:label "deps")
                            (list (list "esbuild" esbuild-0.28.2) (list "node" node-lts))))
     (home-page "https://github.com/xiaolin-zero/import-meta-loader")
     (synopsis "Webpack loader for Vite import.meta expressions")
     (description "This loader transforms import.meta expressions for use with Webpack.")
     (license license:expat))))

(define-public npm-style-dictionary-3.7.1
  (pack-npm-archive
   #:npm-name "style-dictionary" #:version "3.7.1"
   #:source (origin (method url-fetch)
                    (uri "https://codeload.github.com/amzn/style-dictionary/tar.gz/a12a31fe14ca9500c03608c8dc2c35361339af96")
                    (file-name "style-dictionary-3.7.1.tar.gz")
                    (sha256 (base32 "0ikm4zzqxwal93c70yvaqan8kxv81xj7csr1zw18kkxrzg8c8ins")))
   #:source-files '("bin" "lib" "types" "package.json" "index.js" "LICENSE" "NOTICE" "README.md")))

(define-public npm-send-intent-5.0.0
  (pack-npm-archive
   #:npm-name "send-intent" #:version "5.0.0"
   #:directory
   (computed-file "send-intent-5.0.0"
     (with-imported-modules (source-module-closure '((guix build utils)))
       #~(begin
           (use-modules (guix build utils))
           (setenv "PATH" (string-append #$tar "/bin:" #$gzip "/bin:" #$node "/bin"))
           (#$unpack-node-archive
            #$(origin (method url-fetch)
                      (uri "https://codeload.github.com/carsten-klaffke/send-intent/tar.gz/2d71a14bb983477bb5df3b58c2caec7626ec5095")
                      (file-name "send-intent-5.0.0.tar.gz")
                      (sha256 (base32 "0y5krzmxc02xzmzvz2257v7sk9hsp315dciyz876526zfif5hdwv")))
            "source")
           (with-directory-excursion "source"
             (mkdir-p #$output)
             (invoke #$(file-append typescript-5 "/bin/tsc") "--noCheck"
                     "--target" "es2017" "--module" "esnext" "--declaration"
                     "--outDir" (string-append #$output "/dist/esm") "src/index.ts" "src/web.ts")
             (invoke "node" "-e" "const fs=require('fs'),p=require('./package.json');delete p.dependencies['@capacitor/cli'];fs.writeFileSync('package.json',JSON.stringify(p))")
             (for-each (lambda (f) (install-file f #$output))
                       '("LICENSE" "README.md" "package.json"))))))))

(define-public npm-typescript-4.8.2
  (pack-npm-archive #:npm-name "typescript" #:version "4.8.2"
                    #:directory (typescript-4-release "4.8.2" "16hfr9rf2apv6lyzhcdlwzmsyigb9kqp6fnqp2swlgia725cifrk")))

(define-public npm-typescript-4.9.3
  (pack-npm-archive #:npm-name "typescript" #:version "4.9.3"
                    #:directory (typescript-4-release "4.9.3" "0jy6wkz0wn0flrvavixxsafdnqiqz4dg43s66vksalb4qdmrqbsz")))

(define-public npm-typescript-4.9.4
  (pack-npm-archive #:npm-name "typescript" #:version "4.9.4"
                    #:directory (typescript-4-release "4.9.4" "1rksna8dxdqalkm4lyh8ypadad4vfvffki9alk84kv2bvd60ipp2")))

(define-public npm-typescript-4.9.5
  (pack-npm-archive #:npm-name "typescript" #:version "4.9.5"
                    #:directory (typescript-4-release "4.9.5" "02bx3sq5h6a3kg9smxddlbzwhqs5x6bclswkgqhfcg6ayrzwb1m3")))

(define-public npm-typescript-5.4.5
  (pack-npm-archive #:npm-name "typescript" #:version "5.4.5"
                    #:directory (file-append typescript-5.4 "/lib/node_modules/typescript")))

(define-public npm-rollup+rollup-linux-x64-gnu-4.64.3
  (pack-npm-archive #:producer rollup-native-4.64
                    #:npm-name "@rollup/rollup-linux-x64-gnu"
                    #:native-entry "rollup.linux-x64-gnu.node"
                    #:source-files '(("npm/linux-x64-gnu/README.md" "README.md") "LICENSE.md")
                    #:license "MIT"))

(define-public npm-napi-rs+keyring-linux-x64-gnu-2.1.2
  (pack-npm-archive #:producer napi-rs-keyring-native-2.1
                    #:npm-name "@napi-rs/keyring-linux-x64-gnu"
                    #:native-entry "keyring.linux-x64-gnu.node"
                    #:source-files '("README.md" "LICENSE"
                                     ("npm/linux-x64-gnu/LICENSE.third-party.md" "LICENSE.third-party.md"))
                    #:engine ">= 10" #:license "MIT"))

(define-public npm-ubjs+node-linux-x64-gnu-0.31.0-3
  (pack-npm-archive #:producer uniffi-runtime-napi #:version "0.31.0-3"
                    #:npm-name "@ubjs/node-linux-x64-gnu"
                    #:native-entry "uniffi-runtime-napi.linux-x64-gnu.node"
                    #:license "MPL-2.0"))

(define-public npm-trycua+cua-driver-linux-x64-gnu-0.38.0
  (pack-npm-archive
   #:archive-name "cua-driver-linux-x64-gnu-0.38.0.tgz"
   #:source (package-source cua-driver-sdk)
   #:source-files '(("libs/cua-driver/scripts/node-runtime-NOTICE.md" "node-runtime-NOTICE.md"))
   #:files (list (archive-file #:source (plain-file "package.json"
                                         "{\"name\":\"@trycua/cua-driver-linux-x64-gnu\",\"version\":\"0.38.0\",\"os\":[\"linux\"],\"cpu\":[\"x64\"],\"libc\":[\"glibc\"],\"license\":\"MIT AND MPL-2.0\"}")
                               #:destination "package.json")
                 (archive-file #:source (file-append cua-driver-sdk "/lib/libcua_driver_sdk.so")
                               #:destination "libcua_driver_sdk.so")
                 (archive-file #:source (file-append cua-driver-node-runtime "/lib/uniffi-runtime-napi.linux-x64-gnu.node")
                               #:destination "cua_driver_node_runtime.node"))))

(define-public npm-silvia-odwyer+photon-node-0.3.4
  (pack-npm-archive
   #:archive-name "photon-node-0.3.4.tgz"
   #:source (package-source photon-wasm)
   #:source-files '("README.md" "LICENSE.md")
   #:files (cons (archive-file #:source (plain-file "package.json"
                                         "{\"name\":\"@silvia-odwyer/photon-node\",\"version\":\"0.3.4\",\"main\":\"photon_rs.js\",\"types\":\"photon_rs.d.ts\",\"license\":\"Apache-2.0\"}")
                               #:destination "package.json")
                 (map (lambda (file)
                        (archive-file #:source (file-append photon-wasm "/" file)
                                      #:destination file))
                      '("photon_rs.js" "photon_rs.d.ts" "photon_rs_bg.wasm" "photon_rs_bg.wasm.d.ts")))))

(define-public npm-vscode+ripgrep-linux-x64-1.18.0
  (pack-npm-archive
   #:archive-name "ripgrep-linux-x64-1.18.0.tgz"
   #:source (package-source ripgrep)
   #:source-files '("README.md" ("LICENSE-MIT" "LICENSE"))
   #:files (list (archive-file #:source (plain-file "package.json"
                                         "{\"name\":\"@vscode/ripgrep-linux-x64\",\"version\":\"1.18.0\",\"os\":[\"linux\"],\"cpu\":[\"x64\"],\"license\":\"MIT\"}")
                               #:destination "package.json")
                 (archive-file #:source (file-append ripgrep "/bin/rg") #:destination "bin/rg"))))

(define-public npm-quickjs-wasi-3.6.2
  (pack-npm-archive
   #:archive-name "quickjs-wasi-3.6.2.tgz"
   #:files (map (lambda (file)
                  (archive-file #:source (file-append quickjs-wasi "/" file)
                                #:destination file))
                '("package.json" "README.md" "LICENSE" "dist" "quickjs.wasm"
                  "extensions/crypto/crypto.so" "extensions/encoding/encoding.so"
                  "extensions/headers/headers.so" "extensions/url/url.so"
                  "extensions/structured-clone/structured-clone.so"))))
