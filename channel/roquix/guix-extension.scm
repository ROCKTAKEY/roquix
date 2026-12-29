(define-module (roquix guix-extension)
  #:use-module (guix build-system copy)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix search-paths)
  #:export (guix-extension))

(define* (guix-extension command synopsis-text description-text
                         #:key (directories '()) (substitutions '()))
  ;; Keep the channel modules outside (guix extensions ...) until installed.
  (define file (string-append command ".scm"))
  (define root "share/guix/extensions/1.5")
  (define channel-root
    (dirname (dirname (search-path %load-path "roquix/guix-extension.scm"))))
  (define (channel-source path)
    (local-file (canonicalize-path (string-append channel-root "/" path))
                #:recursive? #t))
  (package
    (name (string-append "guix-" command))
    (version "0.1.0")
    (source
     (file-union
      (string-append name "-source")
      (cons (list file (channel-source (string-append "roquix/extensions/" file)))
            (map (lambda (dir) (list dir (channel-source dir))) directories))))
    (build-system copy-build-system)
    (arguments
     (list
      #:install-plan
      #~'((#$file #$(string-append root "/guix/extensions/" file))
          #$@(map (lambda (dir)
                    (list (string-append dir "/")
                          (string-append root "/" dir "/") #:include '(".scm")))
                  directories))
      #:phases
      #~(modify-phases %standard-phases
          (add-before 'install 'register-extension
            (lambda _
              (substitute* #$file
                (("define-module \\(roquix extensions ")
                 "define-module (guix extensions ")
                #$@substitutions))))))
    (native-search-paths
     (list (search-path-specification
            (variable "GUIX_EXTENSIONS_PATH")
            (files (list root "share/guix/extensions")))))
    (home-page "https://github.com/ROCKTAKEY/roquix")
    (synopsis synopsis-text)
    (description description-text)
    (license license:gpl3+)))
