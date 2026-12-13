(define-module (roquix packages logseq cli)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages ocaml)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages))

;; Versions resolved from cli/logseq-cli.opam for OCaml 5.3.  Pin the four
;; Git dependencies that upstream tracks by branch in pin-depends.
(define (dependency name uri file hash)
  (list name (origin
               (method url-fetch)
               (uri uri)
               (file-name file)
               (sha256 (base32 hash)))))

(define %dependencies
  (list
   ;; mldoc 1.5.9 and its OCaml and js_of_ocaml dependencies.
   (dependency "angstrom"
               "https://codeload.github.com/logseq/angstrom/tar.gz/3be9b966dc2bc9ccf9948d17a7b0df1cb526de15"
               "angstrom-3be9b966.tar.gz"
               "1ifzy9hvpg2b7iv596x9hkmqfgwwlxq2r0lmpsmz752byjwpc0ys")
   (dependency "bigstringaf"
               "https://github.com/inhabitedtype/bigstringaf/archive/0.10.0.tar.gz"
               "bigstringaf-0.10.0.tar.gz"
               "0a4zfb1plzvcq42rfkxfm4bkg3q6n5clswzczkgbj4dwbyqgb4pd")
   (dependency "csexp"
               "https://github.com/ocaml-dune/csexp/releases/download/1.5.2/csexp-1.5.2.tbz"
               "csexp-csexp-1.5.2.tbz"
               "1zw7fxlhx5mnf09mrhzk0yf3m4bpiii51194j0cs8ya3pc2ds50s")
   (dependency "gen"
               "https://github.com/c-cube/gen/archive/v1.1.tar.gz"
               "gen-v1.1.tar.gz"
               "1c4wz37k0fgyp3687kf5bcwz4c4hagzaabpcqm72b95sdcavz4v8")
   (dependency "js_of_ocaml"
               "https://github.com/ocsigen/js_of_ocaml/releases/download/6.5.0/js_of_ocaml-6.5.0.tbz"
               "js_of_ocaml-js_of_ocaml-6.5.0.tbz"
               "1x4wj9pvqcms07phpf93fa6hlppkp1a47xlb1hj16njs2wjwx4d9")
   (dependency "mldoc"
               "https://codeload.github.com/mldoc/mldoc/tar.gz/bedae990097fff9251cde34e685bc3cec13c01a3"
               "mldoc-bedae990.tar.gz"
               "00djqk58jcfqyv7l82vymcfv8hclygzrdd23gk89yzcqd4ywp65g")
   (dependency "ppx_deriving"
               "https://github.com/ocaml-ppx/ppx_deriving/releases/download/6.2.0/ppx_deriving-6.2.0.tbz"
               "ppx_deriving-ppx_deriving-6.2.0.tbz"
               "1cgr1p3idf9fcr7dp0arzkd5ggh8g01vfkwdv870vfsjmkalizck")
   (dependency "ppx_deriving_yojson"
               "https://github.com/ocaml-ppx/ppx_deriving_yojson/releases/download/v3.10.0/ppx_deriving_yojson-3.10.0.tbz"
               "ppx_deriving_yojson-ppx_deriving_yojson-3.10.0.tbz"
               "0gwvx389950cpsy4q1d3n99asks44im49xlxn0c1yzr8wijx5lyf")
   (dependency "sedlex"
               "https://github.com/ocaml-community/sedlex/releases/download/v3.8.1/sedlex-3.8.1.tbz"
               "sedlex-sedlex-3.8.1.tbz"
               "1ml2fqmqlg9ygjqgkxr9advsi1mn7x7ni8j35k5c4fcs5afsxvxq")
   (dependency "stringext"
               "https://github.com/rgrinberg/stringext/releases/download/1.6.0/stringext-1.6.0.tbz"
               "stringext-stringext-1.6.0.tbz"
               "1sh6nafi3i9773j5mlwwz3kxfzdjzsfqj2qibxhigawy5vazahfv")
   (dependency "uri"
               "https://github.com/mirage/ocaml-uri/releases/download/v4.4.0/uri-4.4.0.tbz"
               "uri-uri-4.4.0.tbz"
               "1i6ygbqnn6wf6cp015jfkw5biv3899p4rdy7kkjn28fdympazayd")
   (dependency "xmlm"
               "https://codeload.github.com/logseq/xmlm/tar.gz/0b085e97c75fd196649ce2e23c54f9d2502771ca"
               "xmlm-0b085e97.tar.gz"
               "12s8bkcq72mj2klp8s1b00ijf1qvxlvpiba06mrirb67m5q8flag")
   (dependency "yojson"
               "https://github.com/ocaml-community/yojson/releases/download/3.0.0/yojson-3.0.0.tbz"
               "yojson-yojson-3.0.0.tbz"
               "044nqfalczjf28dk8aajpb5wiv8mvbn4jjzgfhja14lvc2klshcr")
   (dependency "cmdliner"
               "https://erratique.ch/software/cmdliner/releases/cmdliner-2.1.2.tbz"
               "cmdliner-cmdliner-2.1.2.tbz"
               "17cbcbb7ajz8yy5xxs65y9myqvy9sn26h3idyz4k2k320lhfd5c3")
   (dependency "cppo"
               "https://github.com/ocaml-community/cppo/archive/v1.8.0.tar.gz"
               "cppo-v1.8.0.tar.gz"
               "03y0pbl1yhz1k39560s2bk08k3gb33mi00c6slwcrj8p0bpahqkf")
   (dependency "dune"
               "https://github.com/ocaml/dune/releases/download/3.24.2/dune-3.24.2.tbz"
               "dune-dune-3.24.2.tbz"
               "0akn9nxam2q6js86r1nh9br7wqdk0d3hz7vh73sxl5h23dlrh9s7")
   (dependency "humanize"
               "https://codeload.github.com/rcmerci/humanize/tar.gz/747879af704dff4dd1897bc0f9a53a361071371c"
               "humanize-747879af.tar.gz"
               "12j59sf4pz642h1gacdblhr2cgc56cvk0kz01fk2cjhshg7xcqhp")
   (dependency "melange"
               "https://github.com/melange-re/melange/releases/download/7.0.1-53/melange-7.0.1-53.tbz"
               "melange-melange-7.0.1-53.tbz"
               "0l2iy06rqnqqnpk9i44v62ina8hk0h8nyhdnwwmq6rwl4r9p85r5")
   (dependency "melange-edn"
               "https://codeload.github.com/logseq/melange-edn/tar.gz/3cb79f278e972388a0a2b2ea1caec7a008a0b956"
               "melange-edn-3cb79f27.tar.gz"
               "01752cdz3qgfwpmqij6fxsdiimqb6w8xb56r18m9l92rzp7v0lkc")
   (dependency "melange-fest"
               "https://github.com/ahrefs/melange-fest/releases/download/0.2.0/melange-fest-0.2.0.tbz"
               "melange-fest-melange-fest-0.2.0.tbz"
               "124w5xaxykyr0blx66cg0m0vsyd0ib09mdc3p6xab1f1kg5qwmwz")
   (dependency "melange-fetch"
               "https://github.com/melange-community/melange-fetch/releases/download/0.2.0/melange-fetch-0.2.0.tbz"
               "melange-fetch-melange-fetch-0.2.0.tbz"
               "1vv52s0sld3jpi7awrfhh6lxqk39nb50zhc6gqbl76yinfvmnb69")
   (dependency "melange-transit"
               "https://codeload.github.com/logseq/melange-transit/tar.gz/38ca92e299cf34c897d9a44091fe86e55b1315ee"
               "melange-transit-38ca92e2.tar.gz"
               "0in8pxswixqyiq5wvw6n3bifcdmg7299s5br0k1dyi1y85d7jabb")
   (dependency "menhir"
               "https://opam.ocaml.org/cache/sha512/aa/aafad186f328ae8dd4cc69af0f30c1a0b208cf5148a7a94c150099be03838503c5ec12918de26cd7f794b5a72f114bc1bae8d81058bd0ea10372a3b06818687e"
               "menhir-archive.tar.gz"
               "1wz4bp1b5ba75f8xwlgzplqd8q4a6b6pg0pb0wsmn7bx0i5l3w39")
   (dependency "ocaml-compiler-libs"
               "https://github.com/janestreet/ocaml-compiler-libs/archive/refs/tags/v0.17.0.tar.gz"
               "ocaml-compiler-libs-v0.17.0.tar.gz"
               "1iydfnys6f5j5ynmxx6ci3lycls1pdkwg9yvgpjrkdhx6pbl95lv")
   (dependency "ppx_derivers"
               "https://github.com/ocaml-ppx/ppx_derivers/archive/1.2.1.tar.gz"
               "ppx_derivers-1.2.1.tar.gz"
               "159vqy616ni18mn0dlv8c2y4h7mb4hahwjn53yrr59yyhzhmwndn")
   (dependency "ppxlib"
               "https://github.com/ocaml-ppx/ppxlib/releases/download/0.39.0/ppxlib-0.39.0.tbz"
               "ppxlib-ppxlib-0.39.0.tbz"
               "0g5y13hrjjbars82kvx1vpbb9sa86lkcmvywr305sgxcvca2h6j4")
   (dependency "rrbvec"
               "https://codeload.github.com/logseq/rrbvec/tar.gz/e1477948b50e6d8d44f9af4222e3cfa201fcd20b"
               "rrbvec-e1477948.tar.gz"
               "0v51sj6sdf099yal8s19iqmicnlisx9abs0z9fp80hdhsai6wcrm")
   (dependency "sexplib0"
               "https://github.com/janestreet/sexplib0/archive/refs/tags/v0.17.0.tar.gz"
               "sexplib0-v0.17.0.tar.gz"
               "12s9wwya9nwrvzfxkjh3v0ax8qs87qmgknz57din7v5qvasi02av")))

(define-public (logseq-ocaml-js source-archive release)
  (package
    (name "logseq-ocaml-js")
    (version release)
    (source source-archive)
    (build-system gnu-build-system)
    (arguments
     (list
      #:tests? #f ; Run the emitted Node tests against the final bundle.
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (replace 'build
            (lambda* (#:key inputs #:allow-other-keys)
              (define prefix (string-append (getcwd) "/tools"))
              (define jobs (number->string (parallel-job-count)))
              (define (unpack name dir)
                (mkdir-p dir)
                (invoke "tar" "xf" (assoc-ref inputs name)
                        "--strip-components=1" "-C" dir))
              (define (build name . packages)
                (let ((packages (if (null? packages) (list name) packages)))
                  (with-directory-excursion name
                    (invoke "dune" "build" "-j" jobs "--release"
                            "--only-packages" (string-join packages ",") "@install")
                    (apply invoke "dune" "install" "--prefix" prefix packages))))
              (setenv "HOME" (getcwd))
              (setenv "PATH" (string-append prefix "/bin:" (getenv "PATH")))
              (setenv "OCAMLPATH" (string-append prefix "/lib"))
              (mkdir-p "tools/bin")
              (for-each (lambda (name) (unpack name name))
                        '("dune" "cmdliner" "cppo" "ppx_derivers" "ocaml-compiler-libs"
                          "sexplib0" "ppxlib" "menhir" "melange" "melange-fetch"))
              (with-directory-excursion "dune"
                (invoke "ocaml" "boot/bootstrap.ml" "-j" jobs)
                (copy-file "_boot/dune.exe" "../tools/bin/dune"))
              (build "dune" "dune-build-info")
              (with-directory-excursion "cmdliner"
                (invoke "make" "all" (string-append "PREFIX=" prefix))
                (invoke "make" "install" (string-append "PREFIX=" prefix)
                        (string-append "LIBDIR=" prefix "/lib/cmdliner")))
              (for-each build '("cppo" "ppx_derivers" "ocaml-compiler-libs"
                                "sexplib0" "ppxlib"))
              (build "menhir" "menhirLib" "menhirSdk" "menhirCST" "menhirGLR" "menhir")
              (for-each (lambda (name) (unpack name name))
                        '("csexp" "gen" "yojson" "sedlex" "js_of_ocaml" "mldoc"))
              (build "csexp")
              (build "dune" "dune-configurator")
              ;; Seq is part of the standard library in OCaml 5.
              (substitute* "gen/src/dune" (("libraries seq") "libraries"))
              (for-each build '("gen" "yojson" "sedlex"))
              (build "js_of_ocaml" "js_of_ocaml-compiler" "js_of_ocaml" "js_of_ocaml-ppx")
              (with-directory-excursion "mldoc"
                (for-each (lambda (name) (unpack name (string-append "vendor/" name)))
                          '("ppx_deriving" "ppx_deriving_yojson" "stringext"
                            "bigstringaf" "angstrom" "uri" "xmlm"))
                (call-with-output-file "vendor/dune"
                  (lambda (port) (display "(vendored_dirs *)\n" port)))
                ;; The Logseq fork of xmlm ships an ocamlbuild project.
                (call-with-output-file "vendor/xmlm/dune-project"
                  (lambda (port)
                    (display "(lang dune 3.5)\n(name xmlm)\n(package (name xmlm))\n" port)))
                (call-with-output-file "vendor/xmlm/src/dune"
                  (lambda (port) (display "(library (name xmlm) (public_name xmlm))\n" port)))
                (invoke "dune" "build" "-j" jobs "--release" "js/lib.bc.js"))
              (build "melange")
              (build "melange-fetch")
              (with-directory-excursion "cli"
                (for-each (lambda (name) (unpack name (string-append "vendor/" name)))
                          '("humanize" "melange-edn" "melange-transit" "rrbvec" "melange-fest"))
                (call-with-output-file "vendor/dune"
                  (lambda (port) (display "(vendored_dirs *)\n" port)))
                (invoke "dune" "build" "-j" jobs "--release" "@bin/melange" "@test/melange"))))
          (replace 'install
            (lambda _
              (install-file "mldoc/_build/default/js/lib.bc.js" #$output)
              (with-directory-excursion "cli/_build/default"
                (for-each (lambda (dir)
                            (copy-recursively dir (string-append #$output "/" dir)))
                          '("bin/logseq_cli_melange" "test/node"))))))))
    (native-inputs (append %dependencies (list (list "ocaml" ocaml-5.3)
                                               (list "bzip2" bzip2))))
    (home-page "https://github.com/logseq/logseq")
    (synopsis "Logseq CLI, parser and test modules compiled from OCaml")
    (description "This package compiles the Logseq command line application and
its tests with Melange and the mldoc parser with js_of_ocaml.")
    (license license:agpl3)))
