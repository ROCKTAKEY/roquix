(define-module (roquix build dart-build-system)
  #:use-module ((guix build gnu-build-system) #:prefix gnu:)
  #:use-module ((guix build copy-build-system) #:prefix copy:)
  #:use-module (guix build utils)
  #:use-module ((srfi srfi-1) #:select (filter))
  #:export (%standard-phases
            build-with-pub
            check-tests
            dart-build))

(define* (prepare-dart #:key inputs (build-directory ".") #:allow-other-keys)
  "Populate the offline Pub cache and point Git dependencies at store paths."
  (setenv "CI" "true")
  (setenv "DART_SUPPRESS_ANALYTICS" "true")
  (setenv "FLUTTER_SUPPRESS_ANALYTICS" "true")
  (let ((sdk (string-append (assoc-ref inputs "dart") "/lib/flutter/bin/cache/dart-sdk/bin")))
    (when (file-exists? sdk)
      (setenv "PATH" (string-append sdk ":" (getenv "PATH")))))
  (setenv "HOME" (string-append (getcwd) "/home"))
  (mkdir-p (getenv "HOME"))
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
  (let ((git-inputs (filter (lambda (input) (string-prefix? "pub-git:" (car input)))
                            inputs)))
    (unless (null? git-inputs)
      (with-directory-excursion build-directory
        (when (file-exists? "pubspec_overrides.yaml")
          (error "refusing to overwrite pubspec_overrides.yaml"))
        (call-with-output-file "pubspec_overrides.yaml"
          (lambda (port)
            (display "dependency_overrides:\n" port)
            (for-each
             (lambda (input)
               (let* ((fields (string-split (car input) #\:))
                      (name (cadr fields))
                      (path (caddr fields)))
                 (format port "  ~a:~%    path: ~a/~a~%" name (cdr input) path)))
             git-inputs))))))
  #t)

(define* (build-with-pub tool #:key build-command (build-directory ".")
                         (pub-get? #t) #:allow-other-keys)
  (with-directory-excursion build-directory
    (when pub-get?
      (invoke tool "pub" "get" "--offline"))
    (apply invoke build-command))
  #t)

(define* (check-tests command #:key (tests? #t) (build-directory ".")
                      #:allow-other-keys)
  (when tests?
    (with-directory-excursion build-directory
      (if (and (file-exists? "test")
               (pair? (find-files "test" "_test\\.dart$")))
          (apply invoke command)
          (format #t "No tests found.~%"))))
  #t)

(define %standard-phases
  (modify-phases gnu:%standard-phases
    (delete 'configure)
    (add-after 'unpack 'prepare-dart prepare-dart)
    (replace 'build
      (lambda args (apply build-with-pub "dart" args)))
    (replace 'check
      (lambda args (apply check-tests '("dart" "test") args)))
    (replace 'install (assoc-ref copy:%standard-phases 'install))))

(define* (dart-build #:key (phases %standard-phases) #:allow-other-keys
                     #:rest args)
  (apply gnu:gnu-build #:phases phases args))
