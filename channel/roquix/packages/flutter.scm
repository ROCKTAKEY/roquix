(define-module (roquix packages flutter)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages base)
  #:use-module (gnu packages admin)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages version-control)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages fontutils)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages gl)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages gtk)
  #:use-module (nonguix build-system binary))

(define %flutter-inputs
  (list (list "glibc" glibc)
        (list "gcc:lib" gcc "lib")
        (list "gtk+" gtk+)
        (list "pango" pango)
        (list "cairo" cairo)
        (list "at-spi2-core" at-spi2-core)
        (list "glib" glib)
        (list "harfbuzz" harfbuzz)
        (list "gdk-pixbuf" gdk-pixbuf)
        (list "libepoxy" libepoxy)
        (list "fontconfig-minimal" fontconfig)
        (list "mesa" mesa)
        (list "zlib" zlib)))

(define %launcher
  (local-file (canonicalize-path
               (search-path %load-path "roquix/packages/flutter/launcher.sh"))))

(define %flutter-phases
  #~(modify-phases %standard-phases
      ;; The archive is available only after unpacking.  Include the Linux
      ;; host tools for Android, but leave target binaries alone.
      (replace 'patchelf
        (lambda* (#:key inputs outputs #:allow-other-keys)
          (define (host-elf? file stat)
            (and (or (string-prefix? "bin/cache/dart-sdk/bin/" file)
                     (string-contains file "/linux-x64"))
                 (elf-file? file)))
          (define (plan file)
            (list file
                  (if (string=? (basename file) "libflutter_linux_gtk.so")
                      '#$(map car %flutter-inputs)
                      '("glibc" "gcc:lib"))))
          ((assoc-ref %standard-phases 'patchelf)
           #:inputs inputs #:outputs outputs
           #:patchelf-plan (map plan (find-files "bin/cache" host-elf?)))))
      (add-after 'install 'install-launchers
        (lambda _
          (let* ((bin (string-append #$output "/bin"))
                 (launcher (string-append bin "/flutter")))
            (mkdir-p bin)
            (copy-file #$%launcher launcher)
            (chmod launcher #o755)
            (substitute* launcher
              (("@bash@") #$(file-append bash-minimal "/bin/bash"))
              (("@out@") #$output)
              (("@path@")
               (string-join
                (map (lambda (input) (string-append input "/bin"))
                     (list #$coreutils #$git-minimal #$util-linux #$which))
                ":")))
            (symlink "flutter" (string-append bin "/dart")))))))

(define-public flutter
  (package
    (name "flutter")
    (version "3.41.9")
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://storage.googleapis.com/flutter_infra_release/releases/"
             "stable/linux/flutter_linux_" version "-stable.tar.xz"))
       (file-name (string-append "flutter_linux_" version "-stable.tar.xz"))
       (sha256
        (base32 "0bmvi3m315f28ckjss1lwfsrds5bjrxg8c5544wp6w15w3fk29ng"))))
    (build-system binary-build-system)
    (supported-systems '("x86_64-linux"))
    (arguments
     (list
      #:validate-runpath? #f
      #:strip-binaries? #f
      #:install-plan ''(("." "lib/flutter"))
      #:phases %flutter-phases))
    (inputs %flutter-inputs)
    (home-page "https://flutter.dev/")
    (synopsis "SDK for building native applications with Dart")
    (description
     "Flutter is Google's UI toolkit for building native applications for
mobile, web, and desktop from a single codebase in Dart.  This package
installs the official Flutter SDK release archive with its bundled
binaries linked against Guix libraries.  Removing engine artifacts
from the archive makes the Flutter tool try to download them again,
so they are all kept.")
    (license license:bsd-3)))
