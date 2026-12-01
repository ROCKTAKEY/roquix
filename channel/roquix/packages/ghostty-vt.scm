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
  #:use-module (roquix packages zig-bootstrap))

(define (archive url digest)
  (origin (method url-fetch) (uri url)
          (sha256 (base16-string->bytevector digest))))

(define ghostty-source
  (archive
   "https://tip.files.ghostty.org/83fb95624b0439ee660c2679b43b38c8b63769cd/libghostty-vt-source.tar.gz"
   "ed57ae9b95581c88f2614e976c1d3f146c02d443a3c26139200eb9de6e645eb4"))

(define (fetch-zig-sources . sources)
  #~(lambda _
      (setenv "HOME" (getcwd))
      ;; --save populates zig-pkg. Use a disposable copy of the
      ;; manifest so the real build checks upstream's pinned hashes.
      (mkdir "zig-deps")
      (copy-file "build.zig.zon" "zig-deps/build.zig.zon")
      (with-directory-excursion "zig-deps"
        (call-with-output-file "build.zig" (lambda (port) #t))
        (for-each (lambda (source)
                    (symlink source "input.tar.gz")
                    (invoke "zig" "fetch" "--save=guix_input" "./input.tar.gz")
                    (delete-file "input.tar.gz"))
                  (list #$@sources)))))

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
               (replace 'configure #$(fetch-zig-sources
                        translate-c-e344433bcce1-source
                        uucode-f37c4071a217-source
                        aro-423d54bb68d0-source
                        pixels-55e83b16d091-source
                        highway-87d4f8893ef4-source
                        wuffs-17877d346f79-source))
               (replace 'build
                 (lambda _
                   (use-modules (ice-9 rdelim))
                   (setenv "HOME" (getcwd))
                   (invoke "zig" "build"
                           (string-append "-j" (number->string (parallel-job-count)))
                           "--system" (string-append (getcwd) "/zig-deps/zig-pkg") "-Demit-lib-vt=true"
                           "-Dcpu=baseline" "-Doptimize=ReleaseFast" "-Dsimd=true"
                           "-Dapp-runtime=none" "-Demit-xcframework=false"
                           "-Demit-themes=false" (string-append "-Dversion-string="
                                     (string-trim-both (call-with-input-file "VERSION" read-line))))))
               (replace 'install
                 (lambda _
                   (install-file "zig-out/lib/libghostty-vt.a"
                                 (string-append #$output "/lib")))))))
    (native-inputs
     (list zig-0.17))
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
            (replace 'configure #$(fetch-zig-sources
                        translate-c-4fd2a2b21dbc-source
                        uucode-7e76fc7fab1e-source
                        aro-aa54487bd727-source
                        pixels-55e83b16d091-source
                        highway-87d4f8893ef4-source
                        wuffs-9e4cd20abe96-source))
            (add-after 'unpack 'select-static-vt-target
              (lambda _
                (copy-file #$(local-file (search-path %load-path
                              "roquix/packages/opencode/pty-ghostty-build.zig"))
                           "build.zig")
                (call-with-output-file "VERSION"
                  (lambda (port) (display "1.3.2-dev+ab0b9da" port)))))))))
    (native-inputs
     (list zig-0.16))))
