(define-module (roquix packages typescript)
  #:use-module (guix build-system copy)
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
    (name "typescript")
    (version "5.9.3")
    (source (origin
              (method url-fetch)
              (uri (string-append "https://registry.npmjs.org/typescript/-/typescript-" version ".tgz"))
              (sha256 (base32 "1lx1hwb5g73x06pylqzgrkran1dlbx8iizrx0mwjhpvxrz4hiq8h"))))
    (build-system copy-build-system)
    (arguments
     (list #:install-plan #~'(("." "lib/node_modules/typescript/"))
           #:phases
           #~(modify-phases %standard-phases
               (add-after 'install 'install-commands
                 (lambda _
                   (mkdir-p (string-append #$output "/bin"))
                   (for-each
                    (lambda (command)
                      (symlink (string-append "../lib/node_modules/typescript/bin/" command)
                               (string-append #$output "/bin/" command)))
                    '("tsc" "tsserver")))))))
    (inputs (list node))
    (home-page "https://www.typescriptlang.org")
    (synopsis "TypeScript compiler and language server")
    (description "TypeScript checks types and compiles TypeScript programs to JavaScript.")
    (license license:asl2.0)))
