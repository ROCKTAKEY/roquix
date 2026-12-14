;;; This file is part of roquix.  See LICENSE for licensing terms.

(define-module (roquix extensions import-maven)
  #:use-module (guix import maven)
  #:use-module (guix read-print)
  #:use-module (guix scripts)
  #:use-module (guix ui)
  #:use-module (guix utils)
  #:use-module (ice-9 match)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-37)
  #:export (guix-import-maven))

(define (show-help)
  (display (G_ "Usage: guix import-maven [OPTION]... GROUP:ARTIFACT:VERSION
Print Guix definitions for Maven Central source JARs.
  -r, --recursive        emit dependencies before their consumers
      --module-name=NAME set Automatic-Module-Name for the requested JAR
      --repository=DIR   read from a local mirror of Maven Central
  -h, --help             display this help
  -V, --version          display version information

Review the generated definitions, including licenses, optional dependencies,
module metadata and project-specific build steps, before use.\n")))

(define %options
  (list (option '(#\h "help") #f #f (lambda _ (show-help) (exit 0)))
        (option '(#\V "version") #f #f
                (lambda _ (show-version-and-exit "guix import-maven")))
        (option '(#\r "recursive") #f #f
                (lambda (o n v r) (acons 'recursive? #t r)))
        (option '("module-name") #t #f
                (lambda (o n v r) (acons 'module-name v r)))
        (option '("repository") #t #f
                (lambda (o n v r) (acons 'repository v r)))))

(define-command (guix-import-maven . args)
  (category packaging)
  (synopsis "import Java libraries from Maven Central source JARs")
  (define opts (parse-command-line args %options (list '()) #:build-options? #f))
  (match (filter-map (match-lambda (('argument . a) a) (_ #f)) opts)
    ((id)
     (catch 'maven-error
       (lambda ()
         (let ((expressions
                (maven->guix-packages id #:recursive? (assoc-ref opts 'recursive?)
                                      #:module-name (assoc-ref opts 'module-name)
                                      #:repository (assoc-ref opts 'repository))))
           (display "(use-modules (guix packages)
             (guix build-system ant)
             ((guix licenses) #:prefix license:)
             (roquix packages java-helpers))\n")
           (for-each (lambda (expression)
                       (newline)
                       (pretty-print-with-comments (current-output-port) expression)
                       (newline))
                     expressions)))
       (lambda (_ message) (leave (G_ "~a~%") message))))
    (_ (leave (G_ "expected one group:artifact:version argument~%")))))
