(define-module (roquix guix-extension)
  #:use-module (guix gexp)
  #:use-module (guix modules)
  #:use-module (ice-9 match)
  #:export (extension-source extension-arguments))

(define (extension-source command)
  ;; Supply the channel modules needed by guild without installing a second
  ;; copy of the channel's importers and registry catalogs in the profile.
  (define module `(roquix extensions ,(string->symbol command)))
  (define (channel-module? name)
    (match name
      (('roquix . _) #t)
      (('guix 'import (or 'bun 'maven 'node-lock 'pub) . _) #t)
      (_ #f)))
  (file-union
   (string-append "guix-" command "-source")
   (map (lambda (name)
          (let ((file (module-name->file-name name)))
            (list (if (equal? name module)
                      (string-append "guix/extensions/" command ".scm")
                      file)
                  (local-file (canonicalize-path (search-path %load-path file))))))
        (source-module-closure (list module) #:select? channel-module?))))

(define* (extension-arguments command #:key (substitutions '())
                              (modules (string-append "^" command "\\.scm$")))
  (define file (string-append "guix/extensions/" command ".scm"))
  (list
   #:scheme-file-regexp modules
   #:phases
   #~(modify-phases %standard-phases
       ;; The checkout uses (roquix extensions ...) so that pulling the
       ;; channel alone never registers a command.
       (add-before 'build 'prepare-extension
         (lambda _
           (substitute* #$file
             (("define-module \\(roquix extensions ")
              "define-module (guix extensions ")
             #$@substitutions)))
       (add-after 'build 'move-to-extension-directory
         (lambda _
           (with-directory-excursion #$output
             (mkdir-p "share/guix/extensions/1.5/guix/extensions")
             (rename-file (string-append "share/guile/site/"
                                         (target-guile-effective-version)
                                         "/" #$file)
                          (string-append "share/guix/extensions/1.5/" #$file))))))))
