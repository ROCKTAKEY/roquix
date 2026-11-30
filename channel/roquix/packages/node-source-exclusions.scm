(define-module (roquix packages node-source-exclusions)
  #:export (%node-source-exclusions))

(define %node-source-exclusions
  '((npm-bare-fs-4.7.3 "prebuilds")
    (npm-bare-os-3.9.3 "prebuilds")
    (npm-bare-url-2.4.5 "prebuilds")
    (npm-cjs-module-lexer-2.2.1 "dist/lexer.js" "dist/lexer.mjs")
    (npm-es-module-lexer-2.3.2 "dist/lexer.cjs" "dist/lexer.js"
                               "dist/lexer.minimal.cjs"
                               "dist/lexer.minimal.js")
    (npm-loader-utils-3.3.1 "lib/hash/md4.js" "lib/hash/xxhash64.js")
    (npm-postject-1.0.0-alpha.6 "dist/api.js")
    (npm-prettier-3.9.6 "plugins/flow.js" "plugins/flow.mjs")
    (npm-tootallnate+quickjs-emscripten-0.23.0
     "dist/generated/emscripten-module.WASM_RELEASE_SYNC.js.map")
    (npm-undici-7.29.0 "lib/llhttp/llhttp-wasm.js"
                       "lib/llhttp/llhttp_simd-wasm.js")))
