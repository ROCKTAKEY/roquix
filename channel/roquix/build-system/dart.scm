(define-module (roquix build-system dart)
  #:use-module (gcrypt base16)
  #:use-module (guix download)
  #:use-module (guix git-download)
  #:use-module ((guix build-system cargo)
                #:select ((define-cargo-inputs . define-pub-inputs)))
  #:use-module (guix store)
  #:use-module (guix utils)
  #:use-module (guix gexp)
  #:use-module (guix monads)
  #:use-module (guix search-paths)
  #:use-module (guix build-system)
  #:use-module (guix build-system gnu)
  #:use-module (guix packages)
  #:use-module (gnu packages base)
  #:re-export (define-pub-inputs)
  #:export (pub-source
            pub-git-source
            %dart-build-system-modules
            lower
            dart-build
            dart-build-system
            pub-inputs))

(define (pub-source name version hash)
  "Return a labeled pub.dev input with the hexadecimal SHA256 from pubspec.lock."
  (let ((id (string-append name "-" version)))
    (list (string-append "pub:" id ":" hash)
          (origin
            (method url-fetch)
            (uri (string-append "https://pub.dev/api/archives/" id ".tar.gz"))
            (sha256 (base16-string->bytevector hash))))))

(define (pub-git-source name url commit path hash)
  "Return a pinned Git input and the package directory within its checkout."
  (list (string-append "pub-git:" name ":" path)
        (origin
          (method git-fetch)
          (uri (git-reference (url url) (commit commit)))
          (file-name (git-file-name name (string-take commit 7)))
          (sha256 (base32 hash)))))

(define* (pub-inputs group #:key (module '(roquix packages dart-packages)))
  "Look up the locked Pub inputs for GROUP in MODULE."
  (let ((lookup (module-ref (resolve-interface module) 'lookup-pub-inputs)))
    (or (lookup group)
        (error "unknown Pub dependency group" group module))))

(define %dart-build-system-modules
  `((roquix build dart-build-system)
    (guix build copy-build-system)
    ,@%default-gnu-imported-modules))

(define (default-dart)
  "Use the Dart SDK shipped with Flutter by default."
  (let ((module (resolve-interface '(roquix packages flutter))))
    (module-ref module 'flutter)))

(define* (lower name
                #:key source inputs native-inputs outputs system target
                (dart (default-dart))
                #:allow-other-keys
                #:rest arguments)
  "Return a bag for NAME from the given arguments."
  (define private-keywords
    '(#:target #:inputs #:native-inputs #:dart))
  (bag
    (name name)
    (system system)
    (host-inputs `(,@(if source
                         `(("source" ,source))
                         '())
                   ,@inputs
                   ,@(standard-packages)))
    (build-inputs `(("dart" ,dart)
                    ("tar" ,tar)
                    ,@native-inputs))
    (outputs outputs)
    (build dart-build)
    (arguments
     (strip-keyword-arguments private-keywords arguments))))

(define* (dart-build name inputs
                     #:key
                     guile source
                     (outputs '("out"))
                     (build-directory ".")
                     (executable ((@ (guix build utils) package-name->name+version) name))
                     (install-plan `((,(string-append build-directory "/" executable)
                                      "bin/")))
                     (build-command `("dart" "compile" "exe"
                                      ,(string-append "bin/" executable ".dart")
                                      "-o" ,executable))
                     (pub-get? #t)
                     (tests? #t)
                     ;; Stripping a Dart executable removes its appended snapshot.
                     (strip-binaries? #f)
                     (search-paths '())
                     (phases '(@ (roquix build dart-build-system)
                                 %standard-phases))
                     (system (%current-system))
                     (target #f)
                     (substitutable? #t)
                     (imported-modules %dart-build-system-modules)
                     (modules '((roquix build dart-build-system)
                                (guix build utils))))
  "Build SOURCE using INSTALL-PLAN, and with INPUTS."
  (define builder
    (with-imported-modules imported-modules
      #~(begin
          (use-modules #$@modules)

          #$(with-build-variables inputs outputs
              #~(dart-build #:source #+source
                            #:system #$system
                            #:outputs %outputs
                            #:inputs %build-inputs
                            #:install-plan
                            '#$(if (pair? install-plan)
                                  (sexp->gexp install-plan)
                                  install-plan)
                            #:build-command
                            '#$(sexp->gexp build-command)
                            #:build-directory #$build-directory
                            #:executable #$executable
                            #:pub-get? #$pub-get?
                            #:tests? #$tests?
                            #:strip-binaries? #$strip-binaries?
                            #:search-paths
                            '#$(map search-path-specification->sexp
                                    search-paths)
                            #:phases #$(if (pair? phases)
                                           (sexp->gexp phases)
                                           phases))))))

  (mlet %store-monad ((guile (package->derivation (or guile (default-guile))
                                                  system #:graft? #f)))
    (gexp->derivation name builder
                      #:system system
                      #:target target
                      #:substitutable? substitutable?
                      #:graft? #f
                      #:guile-for-build guile)))

(define dart-build-system
  (build-system
    (name 'dart)
    (description "Build system for Dart packages")
    (lower lower)))
