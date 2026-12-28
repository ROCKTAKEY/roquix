(define-module (roquix build flutter-build-system)
  #:use-module ((roquix build dart-build-system) #:prefix dart:)
  #:use-module (guix build gremlin)
  #:use-module (guix build utils)
  #:use-module (srfi srfi-1)
  #:export (%standard-phases)
  #:re-export ((dart:dart-build . dart-build)))

(define (make-tree-writable directory)
  (for-each (lambda (file)
              (false-if-exception (make-file-writable file)))
            (find-files directory (lambda _ #t)
                        #:directories? #t)))

(define* (prepare-flutter #:key inputs #:allow-other-keys)
  (set! inputs (remove (lambda (input)
                         (or (string-prefix? "pub:" (car input))
                             (string-prefix? "pub-git:" (car input))))
                       inputs))
  (copy-recursively (string-append (assoc-ref inputs "dart") "/lib/flutter")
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

(define (bundle-directory install-plan outputs)
  ;; The first install rule copies the release bundle into the output.
  (string-append (assoc-ref outputs "out") "/" (cadar install-plan)))

(define* (fix-bundle-runpath #:key inputs outputs install-plan executable
                             #:allow-other-keys)
  (define bundle (bundle-directory install-plan outputs))
  (define lib (string-append bundle "/lib"))
  ;; Prefer libraries shipped in the bundle over those in build inputs.
  (define paths (map cdr inputs))
  (define (library-directory soname)
    (and (not (file-exists? (string-append lib "/" soname)))
         (and=> (search-path paths (string-append "lib/" soname))
                dirname)))
  (define (patch file origin)
    (let ((dirs (delete-duplicates
                 (filter-map library-directory (file-needed file)))))
      (invoke "patchelf" "--set-rpath" (string-join (cons origin dirs) ":") file)))
  ;; The launcher also exposes the runner via a symlink in bin.  Keep its
  ;; library path valid when Guix validates it through either location.
  (patch (string-append bundle "/" executable) lib)
  (for-each (lambda (file) (patch file "$ORIGIN"))
            (find-files lib "(libflutter_linux_gtk|.*_plugin)\\.so$")))

(define* (install-launcher #:key inputs outputs install-plan executable
                           #:allow-other-keys)
  (define bundle (bundle-directory install-plan outputs))
  (define bin (string-append (assoc-ref outputs "out") "/bin"))
  (define command (string-append bin "/" executable))
  (define (input name suffix)
    (string-append (assoc-ref inputs name) suffix))
  (for-each (lambda (file)
              (unless (file-exists? (string-append bundle "/" file))
                (error "missing Flutter bundle file" file)))
            (list executable "lib/libflutter_linux_gtk.so" "lib/libapp.so"
                  "data/icudtl.dat" "data/flutter_assets/AssetManifest.bin"))
  (mkdir-p bin)
  (symlink (string-append bundle "/" executable) command)
  (wrap-program command
    #:sh (input "bash-minimal" "/bin/bash")
    `("LD_LIBRARY_PATH" prefix (,(string-append bundle "/lib") ,(input "mesa" "/lib")))
    `("FONTCONFIG_FILE" = (,(string-append "${FONTCONFIG_FILE:-"
                                          (input "fontconfig-minimal" "/etc/fonts/fonts.conf")
                                          "}")))
    `("XDG_DATA_DIRS" prefix (,(input "gsettings-desktop-schemas" "/share")))
    `("PATH" prefix (,(input "xdg-utils" "/bin")))))

(define %standard-phases
  (modify-phases dart:%standard-phases
    (add-after 'prepare-dart 'prepare-flutter prepare-flutter)
    (replace 'build
      (lambda args (apply dart:build-with-pub "flutter" args)))
    (replace 'check
      (lambda args (apply dart:check-tests '("flutter" "test" "--no-pub") args)))
    (add-after 'install 'install-launcher install-launcher)
    (add-after 'strip 'fix-bundle-runpath fix-bundle-runpath)))
