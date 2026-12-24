(define-module (roquix build dart-build-system)
  #:use-module ((guix build gnu-build-system) #:prefix gnu:)
  #:use-module ((guix build copy-build-system) #:prefix copy:)
  #:use-module (guix build utils)
  #:use-module ((srfi srfi-1) #:select (remove))
  #:export (%standard-phases
            dart-build))

;; Commentary:
;;
;; Builder-side code of the Dart build procedure.  It extends the GNU
;; build procedure with a phase that prepares a writable Flutter SDK
;; copy and Pub cache for offline builds, a build phase that runs
;; `flutter pub get --offline' followed by a configurable build
;; command, and an install phase driven by an install plan.
;;
;; Code:

(define (make-tree-writable directory)
  (for-each (lambda (file)
              (false-if-exception (make-file-writable file)))
            (find-files directory (lambda _ #t)
                        #:directories? #t)))

(define* (prepare-dart #:key inputs #:allow-other-keys)
  "Prepare a writable Flutter SDK and Pub cache for offline building."
  (setenv "HOME" (string-append (getcwd) "/home"))
  (mkdir-p (getenv "HOME"))
  (copy-recursively (string-append (assoc-ref inputs "flutter") "/lib/flutter")
                    "flutter-sdk")
  (make-tree-writable "flutter-sdk")
  ;; The precompiled tool needs no source dependencies.  Keep Flutter
  ;; from resolving its own pubspec against the application cache.
  (invoke "touch" "flutter-sdk/packages/flutter_tools/pubspec.lock")
  (mkdir-p "flutter-sdk/packages/flutter_tools/.dart_tool")
  (call-with-output-file
      "flutter-sdk/packages/flutter_tools/.dart_tool/package_config.json"
    (lambda (port)
      (display "{\"configVersion\":2,\"packages\":[]}\n" port)))
  (setenv "PUB_CACHE" (string-append (getcwd) "/pub-cache"))
  (mkdir-p "pub-cache/hosted-hashes/pub.dev")
  (for-each
   (lambda (input)
     (when (string-prefix? "pub:" (car input))
       (let* ((fields (string-split (car input) #\:))
              (id (cadr fields))
              (hash (caddr fields))
              (directory (string-append "pub-cache/hosted/pub.dev/" id)))
         (mkdir-p directory)
         (invoke "tar" "xzf" (cdr input) "-C" directory)
         ;; Pub compares this digest with pubspec.lock even when offline.
         (call-with-output-file
             (string-append "pub-cache/hosted-hashes/pub.dev/" id ".sha256")
           (lambda (port) (display hash port))))))
   inputs)
  (set! inputs (remove (lambda (input) (string-prefix? "pub:" (car input)))
                       inputs))
  (setenv "CI" "true")
  (unsetenv "JAVA_HOME")
  ;; The Flutter CMake build locates GTK through pkg-config.
  ;; Expose the pkg-config files of every build input, including
  ;; transitive modules such as liblzma.
  (let loop ((paths (map cdr inputs)) (result '()))
    (if (null? paths)
        (setenv "PKG_CONFIG_PATH"
                (string-append
                 (string-join (reverse result) ":")
                 (if (getenv "PKG_CONFIG_PATH")
                     (string-append ":" (getenv "PKG_CONFIG_PATH"))
                     "")))
        (loop (cdr paths)
              (cons (string-append (car paths) "/share/pkgconfig")
                    (cons (string-append (car paths) "/lib/pkgconfig")
                          result)))))
  ;; The Flutter tool builds the Linux runner with a compiler
  ;; named "clang", and its Dart native-assets builder locates
  ;; the linker in the directory of the C compiler.  Guix installs
  ;; compilers and binutils separately, and Guix's clang cannot
  ;; compile against its libstdc++ headers, so present gcc and
  ;; g++ under the clang names together with the binutils linker
  ;; tools in a directory at the head of PATH.  The compiler
  ;; entries must be scripts, not symlinks, because the builder
  ;; resolves symlinks to the compiler directory.
  (mkdir-p "tools")
  (for-each
   (lambda (entry)
     (let ((source (search-input-file inputs
                                      (string-append "/bin/" (cdr entry)))))
       (when source
         (call-with-output-file (string-append "tools/" (car entry))
           (lambda (port)
             (format port "#!~a~%exec ~a \"$@\"~%"
                     (search-input-file inputs "/bin/bash")
                     source)))
         (chmod (string-append "tools/" (car entry)) #o755))))
   '(("clang" . "gcc") ("clang++" . "g++")))
  (let ((binutils-bin
         (dirname (search-input-file inputs "/bin/ld"))))
    (for-each
     (lambda (program)
       (symlink (string-append binutils-bin "/" program)
                (string-append "tools/" program)))
     '("ld" "ar" "ranlib" "as")))
  (setenv "PATH"
          (string-append (string-append (getcwd) "/tools:")
                         (string-append (getcwd) "/flutter-sdk/bin:")
                         (getenv "PATH")))
  ;; Linking against bundled libraries also needs their own
  ;; dependencies (such as libepoxy and libfontconfig), which no
  ;; pkg-config module in the GTK chain provides a library path
  ;; for.
  (let ((library-path
         (string-join
          (map (lambda (path) (string-append path "/lib"))
               (map cdr inputs))
          ":")))
    (setenv "LIBRARY_PATH" library-path)
    (setenv "LD_LIBRARY_PATH" library-path))
  #t)

(define* (build #:key (build-command '("flutter" "build" "linux"
                                       "--release" "--no-pub"))
                      (build-directory ".")
                      (pub-get? #t)
                      #:allow-other-keys)
  (with-directory-excursion build-directory
    (when pub-get?
      (invoke "flutter" "pub" "get" "--offline"))
    (apply invoke build-command))
  #t)

(define %standard-phases
  (modify-phases gnu:%standard-phases
    (delete 'configure)
    (add-after 'unpack 'prepare-dart prepare-dart)
    (replace 'build build)
    (replace 'install (assoc-ref copy:%standard-phases 'install))))

(define* (dart-build #:key inputs (phases %standard-phases)
                     install-plan build-command build-directory pub-get?
                     #:allow-other-keys
                     #:rest args)
  "Build a Dart or Flutter package using PHASES."
  (apply gnu:gnu-build
         #:inputs inputs
         #:phases phases
         #:install-plan install-plan
         #:build-command build-command
         #:build-directory build-directory
         #:pub-get? pub-get?
         args))
