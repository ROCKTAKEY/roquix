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
  #:use-module (roquix packages node-wasm)
  #:use-module (roquix packages playwright)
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

(define-public npm-betteroffice+docx-0.5.1
  (let ((directory (file-append betteroffice-wasm "/npm/docx")))
    (pack-npm-archive
     #:archive-name "docx-0.5.1.tgz"
     #:directory directory
     #:built-files (list (file-append directory "/src/wasm/generated/edit/docx_edit_bg.wasm")
                        (file-append directory "/src/wasm/generated/layout/docx_layout_bg.wasm")
                        (file-append directory "/src/wasm/generated/opc/ooxml_opc_bg.wasm")
                        (file-append directory "/src/wasm/generated/parse/docx_parse_bg.wasm")))))

(define-public npm-betteroffice+pptx-0.5.1
  (let ((directory (file-append betteroffice-wasm "/npm/pptx")))
    (pack-npm-archive
     #:archive-name "pptx-0.5.1.tgz"
     #:directory directory
     #:built-files (list (file-append directory "/src/wasm/generated/pptx_wasm_bg.wasm")))))

(define-public npm-betteroffice+xlsx-0.5.1
  (let ((directory (file-append betteroffice-wasm "/npm/xlsx")))
    (pack-npm-archive
     #:archive-name "xlsx-0.5.1.tgz"
     #:directory directory
     #:built-files (list (file-append directory "/src/wasm/generated/xlsx_wasm_bg.wasm")))))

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

(define-public npm-yuuang+ffi-rs-linux-x64-gnu-1.3.2
  (pack-npm-archive #:producer node-ffi-rs-native
                    #:npm-name "@yuuang/ffi-rs-linux-x64-gnu"
                    #:native-entry "ffi-rs.linux-x64-gnu.node"
                    #:engine ">= 12"
                    #:license "MIT"))

(define-public npm-voidzero-dev+vite-plus-linux-x64-gnu-1.8.0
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

(define-public npm-transcribe-cpp+linux-x64-cpu-vulkan-0.4.1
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
