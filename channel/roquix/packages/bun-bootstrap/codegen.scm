(define-module (roquix packages bun-bootstrap codegen)
  #:use-module (srfi srfi-1)
  #:use-module (guix build-system gnu)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages build-tools)
  #:use-module (gnu packages node)
  #:use-module (gnu packages perl)
  #:use-module (roquix packages bun-bootstrap stages)
  #:use-module (roquix packages bun-bootstrap lock-inputs)
  #:use-module (roquix packages node-xyz))

;; Keep the seedless generator separate from the public runtime until the
;; native build can regenerate its bundles with the resulting executable.
(define-public bun-bootstrap-codegen-1.4.4
  (package
    (name "bun-bootstrap-codegen")
    (version "1.4.4")
    (source (@@ (roquix packages bun-bootstrap stages) %bun-1.4.4-source))
    (build-system gnu-build-system)
    (native-inputs
     (list (list "node" node-latest) (list "esbuild" esbuild-0.25.12)
           (list "ninja" ninja) (list "perl" perl)
           (list "node-modules"
                 ((@@ (roquix packages bun-bootstrap stages)
                      bun-bootstrap-node-modules)
                  version
                  (append-map lookup-bun-lock-inputs
                              '(%bun-1.4.4-npm-inputs
                                %bun-1.4.4-bun-error-npm-inputs
                                %bun-1.4.4-node-fallbacks-npm-inputs))))))
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (add-before 'configure 'prepare-generators
            (lambda* (#:key inputs #:allow-other-keys)
              (setenv "HOME" (getcwd))
              (setenv "GIT_SHA" #$(git-reference-commit
                                   (origin-uri (package-source this-package))))
              (copy-recursively (assoc-ref inputs "node-modules") ".")
              (substitute* "scripts/build/ninja-release.ts"
                (("const pinned = presentNinja.*") "const pinned = presentNinja(cfg);\n"))
              (substitute* "scripts/build/configure.ts"
                (("const esbuild = resolve.*") "const esbuild = 'esbuild';\n"))
              ;; The three locked dependency trees are already present.
              (substitute* "scripts/build/codegen.ts"
                (("const npmCi = .*") "const npmCi = 'test -d $dir/node_modules';\n"))
              ;; Only the first pass needs the Node adapters. On the second
              ;; pass the original four rules find the locally built seed.
              (unless (assoc-ref inputs "seed")
                (copy-file #$(local-file "codegen-run.mjs") "codegen-run.mjs")
                (copy-file #$(local-file "codegen-shim.mjs") "codegen-shim.mjs")
                (invoke "patch" "-p1" "-i" #$(local-file "codegen-fallbacks.patch"))
                (substitute* "scripts/build/configure.ts"
                  (("findBun\\(host.os\\)") "process.execPath"))
                (substitute* "scripts/build/codegen.ts"
                  (("command: codegenCommand\\(bun\\)")
                   "command: codegenCommand(cfg.jsRuntime + ' ' + q(resolve(cfg.cwd, 'codegen-run.mjs')))")
                  (("--target=browser") "--platform=browser")))))
          (replace 'configure
            (lambda _
              (invoke "node" "scripts/build.ts" "--mode=codegen"
                      "--profile=release-local" "--canary=off" "--package-manager=npm"
                      "--configure-only" "--build-dir=build/bootstrap")))
          (replace 'build
            (lambda _
              (invoke "ninja" "-C" "build/bootstrap"
                      "-j" (number->string (parallel-job-count)))))
          (replace 'check
            (lambda _
              (with-directory-excursion "build/bootstrap"
                (invoke "node" #$(local-file "codegen-check.mjs")))
              (with-directory-excursion "build/bootstrap/codegen"
                (for-each (lambda (file)
                            (unless (positive? (stat:size (stat file)))
                              (error "empty generated file" file)))
                          '("InternalModuleRegistryConstants.bin"
                            "WebCoreJSBuiltins.cpp"
                            "generated_bindgen_bun_runtime.rs"
                            "generated_bindgen_bun_jsc.rs")))))
          (replace 'install
            (lambda _
              (substitute* "build/bootstrap/codegen/build_options.rs"
                (("pub const BASE_PATH: .*")
                 (string-append "pub const BASE_PATH: &[u8] = \"" #$source
                                "\".as_bytes();\n"))
                (("pub const CODEGEN_PATH: .*")
                 (string-append "pub const CODEGEN_PATH: &[u8] = \"" #$output
                                "\".as_bytes();\n")))
              (copy-recursively "build/bootstrap/codegen" #$output))))))
    (home-page "https://bun.sh/")
    (synopsis "Generate Bun runtime sources without an installed Bun")
    (description "This package runs the Bun source generators with Node.js
and esbuild to bootstrap the native runtime.")
    (license license:expat)))
