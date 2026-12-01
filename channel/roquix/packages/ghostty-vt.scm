(define-module (roquix packages ghostty-vt)
  #:use-module (gnu packages zig)
  #:use-module (guix base16)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module (roquix packages ghostty-zig-inputs)
  #:use-module (roquix packages zig-bootstrap)
  #:use-module (srfi srfi-1))

(define (archive url digest)
  (origin (method url-fetch) (uri url)
          (sha256 (base16-string->bytevector digest))))

(define ghostty-source
  (archive
   "https://tip.files.ghostty.org/83fb95624b0439ee660c2679b43b38c8b63769cd/libghostty-vt-source.tar.gz"
   "ed57ae9b95581c88f2614e976c1d3f146c02d443a3c26139200eb9de6e645eb4"))

(define-public opencode-rune-ghostty-vt
  (package
    (name "opencode-rune-ghostty-vt")
    (version "1.4.0-83fb956")
    (source ghostty-source)
    (build-system gnu-build-system)
    (supported-systems '("x86_64-linux" "aarch64-linux"))
    (arguments
     (list #:tests? #f
           #:phases
           #~(modify-phases %standard-phases
               (replace 'configure
                 (lambda* (#:key inputs #:allow-other-keys)
                   (mkdir "zig-deps")
                   (for-each
                    (lambda (key)
                      (let ((dir (string-append "zig-deps/" key)))
                        (mkdir dir)
                        (invoke "tar" "xf" (assoc-ref inputs key)
                                "--strip-components=1" "-C" dir)))
                    (map car (filter (lambda (entry)
                                   (or (string-prefix? "N-V-" (car entry))
                                       (string-prefix? "uucode-" (car entry))
                                       (string-prefix? "aro-" (car entry))
                                       (string-prefix? "translate_c-" (car entry))))
                                 inputs)))))
               (replace 'build
                 (lambda _
                   (use-modules (ice-9 rdelim))
                   (setenv "HOME" (getcwd))
                   (invoke "zig" "build"
                           (string-append "-j" (number->string (parallel-job-count)))
                           "--system" (string-append (getcwd) "/zig-deps") "-Demit-lib-vt=true"
                           "-Dcpu=baseline" "-Doptimize=ReleaseFast" "-Dsimd=true"
                           "-Dapp-runtime=none" "-Demit-xcframework=false"
                           "-Demit-themes=false" (string-append "-Dversion-string="
                                     (string-trim-both (call-with-input-file "VERSION" read-line))))))
               (replace 'install
                 (lambda _
                   (install-file "zig-out/lib/libghostty-vt.a"
                                 (string-append #$output "/lib")))))))
    (native-inputs
     `(("zig" ,zig-0.17)
       ,@(map (lambda (entry)
                (list (car entry) (apply archive (cdr entry))))
              %zig-packages)))
    (home-page "https://ghostty.org/")
    (synopsis "Ghostty terminal emulation library for Rune")
    (description "This static library provides the terminal emulator used by OpenCode Rune.")
    (license license:expat)))

;; The PTY daemon's FFI bindings target an older Ghostty ABI.
(define-public opencode-pty-ghostty-vt
  (package
    (inherit opencode-rune-ghostty-vt)
    (name "opencode-pty-ghostty-vt")
    (version "1.3.2-dev-ab0b9da")
    (source (origin
              (inherit (archive
             "https://codeload.github.com/ghostty-org/ghostty/tar.gz/ab0b9da9e88fcb4b0533a1854e84628f663930af"
             "651ffa67e98060bc41aac04fcab45f71fb9998eb265957d85a89218ecf94d50b"))
              (file-name "ghostty-ab0b9da.tar.gz")))
    (arguments
     (substitute-keyword-arguments (package-arguments opencode-rune-ghostty-vt)
       ((#:phases phases)
        #~(modify-phases #$phases
            (add-after 'unpack 'select-static-vt-target
              (lambda _
                (copy-file #$(local-file (search-path %load-path
                              "roquix/packages/opencode/pty-ghostty-build.zig"))
                           "build.zig")
                (call-with-output-file "VERSION"
                  (lambda (port) (display "1.3.2-dev+ab0b9da" port)))))))))
    (native-inputs
     `(("zig" ,zig-0.16)
       ,@(map (lambda (entry)
                (list (car entry) (apply archive (cdr entry))))
              %pty-zig-packages)))))
