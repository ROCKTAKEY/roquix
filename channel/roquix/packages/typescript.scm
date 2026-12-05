(define-module (roquix packages typescript)
  #:use-module (guix utils)
  #:use-module (gnu packages node)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix download)
  #:use-module (ice-9 match)
  #:use-module (guix build-system go)
  #:use-module (gnu packages golang)
  #:use-module (gnu packages compression)
  #:use-module ((guix licenses) #:prefix license:))

(define-public typescript-native
  (let ((commit "2bd066d87f5bafd315be9f40889d0a60b9e58e0b")
        (modules '(("github.com/go-json-experiment/json" "v0.0.0-20260623181947-01eb4420fa68" "02kmby4pli333xys015lwbh9z4msinmyh4s6kig2j6lmxdq5gr2l")
                    ("golang.org/x/sync" "v0.21.0" "1rvb5s73f2c58hy7ra059l5bsaak9ca268bfdy1j8zyy4f84argf")
                    ("golang.org/x/text" "v0.38.0" "1cr40kyl7gpy3z0r8q4vgpjgbq43yzw0zbiihv3wsqxc29i2d65y")
                    ("github.com/klauspost/cpuid/v2" "v2.2.10" "1zwdw0g0if3yyr5ibv8pkis6nlbwf14jvdsiqmylgvrcl9gnd2fv")
                    ("github.com/zeebo/xxh3" "v1.1.0" "1ldwi6k082fvs48zc6jzcvxqvyd6mkmigcii7lgzh5r3j1bndlqc")
                    ("github.com/mackerelio/go-osstat" "v0.2.7" "077hf8bfkjfyqk4c8z831ivpxsz0q35zq53jv6g84qrs9pgc7ahc")
                    ("golang.org/x/sys" "v0.46.0" "1mrksncyy6p3lr63gp6z2m6xdvmijzjhk7dxrmhd512qpjv87p1n")
                    ("golang.org/x/term" "v0.44.0" "1xv2030pzdvwg23d45hvmflq4g4r4vgnbs620vc9g9hj01jcc874"))))
    (package
      (name "typescript-native")
      (version "7.0.2")
      (source (origin
                (method url-fetch)
                (uri (string-append "https://codeload.github.com/microsoft/typescript-go/tar.gz/" commit))
                (file-name (string-append name "-" version ".tar.gz"))
                (sha256 (base32 "0681a247pa93rhqg7yg9sc5sadpfbr26y7mpb3dd137nngdlgjsw"))))
      (build-system go-build-system)
      (arguments
       (list #:go go-1.26
             #:unpack-path "github.com/microsoft/typescript-go"
             #:import-path "github.com/microsoft/typescript-go/cmd/tsgo"
             #:install-source? #f
             #:phases
             #~(modify-phases %standard-phases
                 (add-before 'build 'unpack-go-modules
                   (lambda* (#:key inputs #:allow-other-keys)
                     (for-each
                      (lambda (entry)
                        (let* ((module (car entry))
                               (destination (string-append "src/" module)))
                          (mkdir-p (dirname destination))
                          (invoke "unzip" "-q" (assoc-ref inputs module) "-d" "go-modules")
                          (rename-file (string-append "go-modules/" module "@"
                                                      (cadr entry))
                                       destination)))
                      '#$(map (lambda (entry) (list (car entry) (cadr entry))) modules)))))))
      (native-inputs
       (cons (list "unzip" unzip)
             (map (match-lambda
                    ((module version hash)
                     (list module (origin
                                    (method url-fetch)
                                    (uri (string-append "https://proxy.golang.org/" module "/@v/" version ".zip"))
                                    (file-name (string-append (basename module) "-" version ".zip"))
                                    (sha256 (base32 hash))))))
                  modules)))
      (home-page "https://github.com/microsoft/typescript-go")
      (synopsis "Native TypeScript compiler")
      (description "This package builds the Go implementation of the TypeScript compiler.")
      (license license:asl2.0))))

(define-public typescript-5
  (package
    (inherit (@ (gnu packages node-xyz) node-typescript))
    (name "typescript")
    (version "5.9.3")
    (arguments
     (substitute-keyword-arguments (package-arguments (@ (gnu packages node-xyz) node-typescript))
       ((#:phases phases)
        #~(modify-phases #$phases
            (add-before 'build 'bootstrap-from-source
              (lambda _
                (delete-file-recursively "lib")
                (mkdir "lib")
                (substitute* "scripts/build/projects.mjs"
                  (("\"-b\", ...args") "\"-b\", \"--noCheck\", ...args"))))))))
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeload.github.com/microsoft/TypeScript/tar.gz/v" version))
              (file-name (string-append name "-" version ".tar.gz"))
              (sha256 (base32 "0jkcsdjkp4pwf958z86d123im7b2vmgikbyx3c6jj1b31m1s4wfk"))))))

(define-public (typescript-4-release release hash)
  (package
    (inherit typescript-5)
    (version release)
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeload.github.com/microsoft/TypeScript/tar.gz/v" release))
              (file-name (string-append "typescript-" release ".tar.gz"))
              (sha256 (base32 hash))))
    (build-system (@ (guix build-system gnu) gnu-build-system))
    (native-inputs (list node typescript-5 (@ (gnu packages python) python)))
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (replace 'build
                 (lambda _
                   (delete-file-recursively "lib")
                   (mkdir "lib")
                   (if (file-exists? "scripts/processDiagnosticMessages.ts")
                       (begin
                         (invoke "tsc" "--noCheck" "--target" "es2018" "--module" "commonjs"
                                 "--outDir" "tools" "scripts/processDiagnosticMessages.ts")
                         (invoke "node" "tools/processDiagnosticMessages.js" "src/compiler/diagnosticMessages.json"))
                       (invoke "node" "scripts/processDiagnosticMessages.mjs" "src/compiler/diagnosticMessages.json"))
                   (invoke "node" #$(local-file (canonicalize-path (search-path %load-path
                                    "roquix/packages/typescript/build-4.cjs")))
                           #$(file-append typescript-5 "/lib/node_modules/typescript"))
                   (if (file-exists? "scripts/buildProtocol.ts")
                       (begin
                         (invoke "tsc" "--noCheck" "--target" "es2018" "--module" "commonjs"
                                 "--outDir" "tools" "scripts/buildProtocol.ts")
                         (invoke "node" "tools/buildProtocol.js" "src/server/protocol.ts"
                                 "lib/typescriptServices.d.ts" "lib/protocol.d.ts"))
                       (invoke "node" "scripts/buildProtocol.mjs" "src/server/protocol.ts"
                               "lib/typescriptServices.d.ts" "lib/protocol.d.ts"))
                   (invoke "python3" #$(local-file (canonicalize-path (search-path %load-path
                                        "roquix/packages/typescript/locales.py"))))))
               (replace 'check
                 (lambda _
                   (invoke "node" "-e" "if(require('./lib/typescript').version !== process.argv[1])throw Error('version')" #$release)
                   (call-with-output-file "example.ts" (lambda (port) (display "const value: number = 42;" port)))
                   (invoke "node" "bin/tsc" "example.ts")))
               (replace 'install
                 (lambda _
                   (mkdir-p #$output)
                   (for-each (lambda (file) (copy-recursively file (string-append #$output "/" file)))
                             '("package.json" "bin" "lib" "LICENSE.txt" "README.md" "ThirdPartyNoticeText.txt")))))))))

(define-public typescript-5.4
  (package
    (inherit typescript-5)
    (version "5.4.5")
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeload.github.com/microsoft/TypeScript/tar.gz/v" version))
              (file-name (string-append "typescript-" version ".tar.gz"))
              (sha256 (base32 "0pqzk552635mpsqfymasv6g5ii2563sp6czr2ynaa4h7g66m0pp2"))))
    (arguments
     (substitute-keyword-arguments (package-arguments typescript-5)
       ((#:phases phases)
        #~(modify-phases #$phases
            (add-before 'patch-dependencies 'remove-5.4-test-dependencies
              (lambda _
                (modify-json
                 (delete-dependencies
                  '("@types/glob" "@types/microsoft__typescript-etw"
                    "@typescript-eslint/eslint-plugin" "@typescript-eslint/parser"
                    "eslint-plugin-local" "eslint-plugin-no-null"
                    "eslint-plugin-simple-import-sort" "node-fetch")))))
            (add-before 'build 'prepare-5.4-build-scripts
              (lambda _
                ;; The 5.4 scripts use multiline imports for the watch/test tasks.
                (for-each
                 (lambda (file)
                   (invoke "node" "-e"
                           "const fs=require('fs'),f=process.argv[1],s=fs.readFileSync(f,'utf8');fs.writeFileSync(f,s.replace(/import [{][^{}]+[}] from \"@esfx[/]canceltoken\";/g,''))" file))
                 '("Herebyfile.mjs" "scripts/build/utils.mjs" "scripts/build/tests.mjs"))
                (substitute* "scripts/dtsBundler.mjs"
                  (("import [*] as ts from") "import ts from"))
                (substitute* "scripts/build/projects.mjs"
                  (("\"./built/local/tsc.js\"")
                   (string-append "\"" #$(file-append typescript-5 "/lib/node_modules/typescript/lib/tsc.js") "\"")))))))))))
