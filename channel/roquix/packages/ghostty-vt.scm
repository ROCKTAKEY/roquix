(define-module (roquix packages ghostty-vt)
  #:use-module (gnu packages zig)
  #:use-module (guix base16)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module (roquix packages zig-bootstrap)
  #:use-module (srfi srfi-1))

(define (archive url digest)
  (origin (method url-fetch) (uri url)
          (sha256 (base16-string->bytevector digest))))

(define ghostty-source
  (archive
   "https://tip.files.ghostty.org/83fb95624b0439ee660c2679b43b38c8b63769cd/libghostty-vt-source.tar.gz"
   "ed57ae9b95581c88f2614e976c1d3f146c02d443a3c26139200eb9de6e645eb4"))

(define %zig-packages
  '(("translate_c-2.0.0-Q_BUWltOBwBYABF84EUL208pIFeUIwbBs29FmVBaafN5"
     "https://deps.files.ghostty.org/translate_c-02ff0c523fb92a38939b04d0145c4a9602a74d56.tar.gz"
     "e344433bcce14759529e58ea600e67d7c39846b1775b122f88db7cb4dad58591")
    ("uucode-0.2.0-ZZjBPoGFVgCiflJNFc6Io8xzC67B6PA5bUkk4LT0kCxg"
     "https://deps.files.ghostty.org/uucode-ea62149739404a73c202b48a33bf6dd2af4bd9b0.tar.gz"
     "f37c4071a217853450d084cb9c12b6d4b68f887eb9cb42fe77a84f86056eacbf")
    ("aro-0.0.0-JSD1QtuBNwCASyBtNF3pqTl_W3oAJQGEVyFAtrBSE_Pa"
     "https://codeload.github.com/Vexu/arocc/tar.gz/d0c8c4d9c55daa7ef6e40cf0f630a5b5e900989b"
     "423d54bb68d08b457459e9467832ddf8049611563ebb0fef9867e13d94513d98")
    ("N-V-__8AADYiAAB_80AWnH1AxXC0tql9thT-R-DYO1gBqTLc"
     "https://deps.files.ghostty.org/pixels-12207ff340169c7d40c570b4b6a97db614fe47e0d83b5801a932dcd44917424c8806.tar.gz"
     "55e83b16d091082502bf149bf457f31f42092c5982650e3ffbae7b48871bf11a")
    ("N-V-__8AAGmZhABbsPJLfbqrh6JTHsXhY6qCaLAQyx25e0XE"
     "https://deps.files.ghostty.org/highway-66486a10623fa0d72fe91260f96c892e41aceb06.tar.gz"
     "87d4f8893ef4e08f224973608ffebf94268a81380ba79c12e8841968c80aa212")
    ("N-V-__8AAP5JWgCGP_AD0teWpa4krRvE9VPZzvviGdbmN4jI"
     "https://deps.files.ghostty.org/wuffs-7411f488fe2e2c205c3d3b3d28638b7356522930.tar.gz"
     "17877d346f7988651d6c62e45b2e3b05c86809a6442c5e34612374b2a9719a1c")))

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

(define %pty-zig-packages
  (append
   (filter (lambda (entry)
             (member (car entry)
                     '("N-V-__8AADYiAAB_80AWnH1AxXC0tql9thT-R-DYO1gBqTLc"
                       "N-V-__8AAGmZhABbsPJLfbqrh6JTHsXhY6qCaLAQyx25e0XE")))
           %zig-packages)
   '(
     ("translate_c-0.0.0-Q_BUWj8_BwCr4na219OimiKKj4IVSq0aKtMXCQmIk4AB"
      "https://deps.files.ghostty.org/translate_c-a916baf225a3cfc93a982225462db612604ae290.tar.gz"
      "4fd2a2b21dbc49c22bea6854a59a7568dc77183760531ace3cf8da1267696afd")
     ("uucode-0.2.0-ZZjBPlK5VADj7fdoq7G8LIHzD5o6FSkcBXXrRWr4jnrA"
      "https://deps.files.ghostty.org/uucode-2826a37a4562284fdacd8fa029d49509cc9bffcd.tar.gz"
      "7e76fc7fab1e7ac728c52b35bbb3e5b8c639841abfc7fe1a4bcb13050594bc9e")
     ("N-V-__8AAAzZywE3s51XfsLbP9eyEw57ae9swYB9aGB6fCMs"
      "https://deps.files.ghostty.org/wuffs-122037b39d577ec2db3fd7b2130e7b69ef6cc1807d68607a7c232c958315d381b5cd.tar.gz"
      "9e4cd20abe96e6c4c6ede9c3057108860126e7be2e2c3e35515476c250be1c13")
     ("aro-0.0.0-JSD1Qk8rOQDnuVcD4jAwMpHitA6pADRKzQ7M7hKRwxvD"
      "https://codeload.github.com/Vexu/arocc/tar.gz/ecbc5c799574e0da2758a961b12efa586007f03c"
      "aa54487bd727e8fa36744ff0a824dedb2f4ca45f4c2d4d9d2437cf5fd3d0ad1a"))))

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
