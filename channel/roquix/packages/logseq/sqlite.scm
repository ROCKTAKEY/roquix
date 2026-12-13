(define-module (roquix packages logseq sqlite)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix download)
  #:use-module (guix build-system gnu)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages tcl)
  #:use-module (gnu packages web)
  #:use-module (gnu packages node)
  #:use-module (roquix packages wasm))

(define-public logseq-sqlite-wasm
  (package
    (name "logseq-sqlite-wasm")
    (version "3.51.2")
    (source
     (origin
       (method url-fetch)
       (uri "https://www.sqlite.org/2026/sqlite-src-3510200.zip")
       (sha256
        (base32 "0a88y8bkhsj9v09vvk76frcf1xrzphbpjpfxk56l2yah5mv0y4c5"))))
    (build-system gnu-build-system)
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (replace 'configure
            (lambda _
              (setenv "HOME" (getcwd))
              (setenv "EM_CACHE" (string-append (getcwd) "/em-cache"))
              (setenv "EMCC_CORES" "4")
              (invoke "sh" "configure" "--disable-shared")
              (call-with-output-file "ext/wasm/config.make"
                (lambda (port)
                  (format port "bin.bash = ~a~%bin.emcc = emcc~%bin.wasm-strip = wasm-strip~%SHELL = $(bin.bash)~%"
                          (which "bash"))))))
          (replace 'build
            (lambda _
              (invoke "make" "sqlite3.c")
              (invoke "make" "-C" "ext/wasm" "CC=gcc" "jswasm/sqlite3.mjs")))
          (replace 'check
            (lambda _
              (invoke "node" "--check" "ext/wasm/jswasm/sqlite3.mjs")
              (invoke "wasm-validate" "ext/wasm/jswasm/esm/sqlite3.wasm")))
          (replace 'install
            (lambda _
              (install-file "ext/wasm/jswasm/sqlite3.mjs" #$output)
              (install-file "ext/wasm/jswasm/esm/sqlite3.wasm" #$output))))))
    (native-inputs (list emscripten-4 wabt tcl unzip node))
    (home-page "https://sqlite.org/wasm/")
    (synopsis "SQLite WebAssembly module for Logseq")
    (description "This package builds SQLite and its JavaScript interface
for use in the browser database worker.")
    (license license:public-domain)))
