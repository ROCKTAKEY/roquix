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

;; The bundled Dart and engine binaries only need the C library
;; (and, for a few, libstdc++).
(define %flutter-glibc-runpath
  '("glibc" "gcc:lib"))

;; The engine library additionally needs the GTK stack.
(define %flutter-gtk-runpath
  '("glibc" "gcc:lib" "gtk+" "pango" "cairo" "at-spi2-core" "glib"
    "harfbuzz" "gdk-pixbuf" "libepoxy" "fontconfig-minimal" "mesa"
    "zlib"))

(define %flutter-glibc-files
  '("bin/cache/dart-sdk/bin/dart"
    "bin/cache/dart-sdk/bin/dartvm"
    "bin/cache/dart-sdk/bin/dartaotruntime"
    "bin/cache/dart-sdk/bin/dartaotruntime_tsan"
    "bin/cache/dart-sdk/bin/dartaotruntime_asan"
    "bin/cache/dart-sdk/bin/dartaotruntime_msan"
    "bin/cache/dart-sdk/bin/utils/gen_snapshot"
    "bin/cache/dart-sdk/bin/utils/wasm-opt"
    "bin/cache/dart-sdk/bin/snapshots/dart_mcp_server_aot.dart.snapshot"
    "bin/cache/dart-sdk/bin/snapshots/dartdevc_aot.dart.snapshot"
    "bin/cache/dart-sdk/bin/snapshots/frontend_server_aot.dart.snapshot"
    "bin/cache/dart-sdk/bin/snapshots/dartdev_aot.dart.snapshot"
    "bin/cache/dart-sdk/bin/snapshots/dart2bytecode.dart.snapshot"
    "bin/cache/dart-sdk/bin/snapshots/dds_aot.dart.snapshot"
    "bin/cache/dart-sdk/bin/snapshots/dart2js_aot.dart.snapshot"
    "bin/cache/dart-sdk/bin/snapshots/dart2wasm_product.snapshot"
    "bin/cache/dart-sdk/bin/snapshots/kernel_worker_aot.dart.snapshot"
    "bin/cache/dart-sdk/bin/snapshots/gen_kernel_aot.dart.snapshot"
    "bin/cache/dart-sdk/bin/snapshots/analysis_server_aot.dart.snapshot"
    "bin/cache/dart-sdk/bin/snapshots/dart_tooling_daemon_aot.dart.snapshot"
    "bin/cache/artifacts/engine/android-arm-profile/linux-x64/gen_snapshot"
    "bin/cache/artifacts/engine/android-arm-release/linux-x64/gen_snapshot"
    "bin/cache/artifacts/engine/android-arm64-profile/linux-x64/gen_snapshot"
    "bin/cache/artifacts/engine/android-arm64-release/linux-x64/gen_snapshot"
    "bin/cache/artifacts/engine/android-x64-profile/linux-x64/gen_snapshot"
    "bin/cache/artifacts/engine/android-x64-release/linux-x64/gen_snapshot"
    "bin/cache/artifacts/engine/linux-x64/font-subset"
    "bin/cache/artifacts/engine/linux-x64/frontend_server_aot.dart.snapshot"
    "bin/cache/artifacts/engine/linux-x64/libtessellator.so"
    "bin/cache/artifacts/engine/linux-x64/libpath_ops.so"
    "bin/cache/artifacts/engine/linux-x64/flutter_tester"
    "bin/cache/artifacts/engine/linux-x64/gen_snapshot"
    "bin/cache/artifacts/engine/linux-x64/impellerc"
    "bin/cache/artifacts/engine/linux-x64-profile/gen_snapshot"
    "bin/cache/artifacts/engine/linux-x64-release/gen_snapshot"))

(define %flutter-gtk-files
  '("bin/cache/artifacts/engine/linux-x64/libflutter_linux_gtk.so"
    "bin/cache/artifacts/engine/linux-x64-profile/libflutter_linux_gtk.so"
    "bin/cache/artifacts/engine/linux-x64-release/libflutter_linux_gtk.so"))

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
      #:patchelf-plan
      (list 'quote
            (append (map (lambda (file)
                           (list file %flutter-glibc-runpath))
                         %flutter-glibc-files)
                    (map (lambda (file)
                           (list file %flutter-gtk-runpath))
                         %flutter-gtk-files)))
      #:install-plan ''(("." "lib/flutter"))
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'install 'install-launchers
            (lambda _
              ;; Flutter writes engine stamps and locks inside the SDK.
              ;; Publish a complete writable copy atomically per store item.
              (mkdir-p (string-append #$output "/bin"))
              (for-each
               (lambda (tool)
                 (let ((file (string-append #$output "/bin/" tool)))
                   (call-with-output-file file
                     (lambda (port)
                       (format port "#!~a/bin/bash
set -eu
export PATH=~a/bin:~a/bin:~a/bin:~a/bin:${PATH}
export FLUTTER_SUPPRESS_ANALYTICS=true
export DART_SUPPRESS_ANALYTICS=true
sdk=\"${XDG_CACHE_HOME:-$HOME/.cache}/guix-flutter/~a\"
if [ ! -d \"$sdk\" ]; then
  mkdir -p \"${sdk%/*}\"
  ( flock 9
    if [ ! -d \"$sdk\" ]; then
      tmp=$(mktemp -d \"$sdk.XXXXXX\")
      trap 'rm -rf \"$tmp\"' EXIT
      cp -R --preserve=timestamps ~a/lib/flutter/. \"$tmp/\"
      chmod -R u+w \"$tmp\"
      mv -T \"$tmp\" \"$sdk\"
    fi
  ) 9>\"$sdk.lock\"
fi
exec \"$sdk/bin/~a\"~a \"$@\"
" #$bash-minimal #$coreutils #$git-minimal #$util-linux
                               #$which (basename #$output) #$output tool
                               (if (string=? tool "flutter")
                                   " --no-version-check"
                                   ""))))
                   (chmod file #o755)))
               '("dart" "flutter")))))))
    (inputs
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
