;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2026 ROCKTAKEY <rocktakey@gmail.com>
;;;
;;; This file is part of roquix.
;;;
;;; roquix is free software; you can redistribute it and/or modify it
;;; under the terms of the GNU General Public License as published by
;;; the Free Software Foundation; either version 3 of the License, or (at
;;; your option) any later version.

(define-module (guix import bun)
  #:use-module (gcrypt hash)
  #:use-module (guix base32)
  #:use-module (guix base64)
  #:use-module (roquix npm-archive)
  #:use-module (roquix import npm-archive)
  #:use-module (guix build utils)
  #:use-module (guix http-client)
  #:use-module (guix import bun lock)
  #:use-module ((guix import utils)
                #:select (download-git-repository))
  #:use-module (guix read-print)
  #:use-module (guix ui)
  #:use-module (guix utils)
  #:use-module (ice-9 match)
  #:use-module (ice-9 rdelim)
  #:use-module (rnrs bytevectors)
  #:use-module (srfi srfi-1)
  #:export (bun-lock->expression
            bun-lock-expression->entry
            extract-bun-lock-inputs
            find-bun-lock-inputs-location
            resolve-bun-lock-hashes
            update-bun-lock-inputs!))

(define (download-git-commit url commit)
  (download-git-repository url `(commit . ,commit)))

(define* (resolve-bun-lock-hashes expression
                                  #:key
                                  (fetch-url http-fetch)
                                  (fetch-git download-git-commit))
  "Download every source marker in EXPRESSION and replace it with its hash.

HTTP source hashes are SHA-256 digests of the bytes returned by FETCH-URL.
Git source hashes are Guix nar hashes returned by FETCH-GIT.  Results are
memoized within one import so repeated lock entries do not download twice."
  (define url-hashes (make-hash-table))
  (define git-hashes (make-hash-table))

  (define (url-hash url)
    (or (hash-ref url-hashes url)
        (let ((port (fetch-url url)))
          (unless (port? port)
            (leave (G_ "failed to download Bun source '~a'~%") url))
          (let ((hash
                 (dynamic-wind
                   (const #t)
                   (lambda ()
                     (bytevector->nix-base32-string
                      (port-sha256 port)))
                   (lambda ()
                     (close-port port)))))
            (hash-set! url-hashes url hash)
            hash))))

  (define (git-hash url commit)
    (let ((key (string-append url "\0" commit)))
      (or (hash-ref git-hashes key)
          (call-with-values
              (lambda ()
                (fetch-git url commit))
            (lambda (actual-commit checkout hash)
              (unless (string=? actual-commit commit)
                (leave
                 (G_ "Git source '~a' resolved '~a' instead of '~a'~%")
                 url actual-commit commit))
              (hash-set! git-hashes key hash)
              hash)))))

  (let rewrite ((value expression))
    (match value
      (('bun-import-url-hash (? string? url))
       (url-hash url))
      (('bun-import-git-hash (? string? url) (? string? commit))
       (git-hash url commit))
      ((head . tail)
       (cons (rewrite head) (rewrite tail)))
      (_ value))))

(define* (bun-lock->expression lock
                               #:key source (project ".")
                               (fetch-url http-fetch)
                               (fetch-git download-git-commit)
                               bun-command)
  "Return an automatically named definition expression for Bun LOCK.

Text locks are parsed entirely in Guile.  Legacy binary locks realize the
channel's source-built Bun package for conversion.  Every source is downloaded
and hashed by this importer; lockfile integrity values are not used as Guix
origin hashes."
  (resolve-bun-lock-hashes
   (if bun-command
       (bun-lock-file->expression
        lock
        #:source source
        #:project project
        #:bun-command bun-command)
       (bun-lock-file->expression
        lock
        #:source source
        #:project project))
   #:fetch-url fetch-url
   #:fetch-git fetch-git))

(define (bun-lock-expression->entry expression)
  "Convert (define NAME PACKAGES) into a define-bun-lock-inputs entry."
  (match expression
    (('define (? symbol? name) _)
     `(,name => ,name))
    (_
     (leave (G_ "Bun importer produced an invalid definition~%")))))

(define (find-bun-lock-inputs-location file)
  "Return the source location of FILE's define-bun-lock-inputs table."
  (find-definition-location file 'lookup-bun-lock-inputs
                            #:define-prefix 'define-bun-lock-inputs))

(define* (extract-bun-lock-inputs file #:key exclude)
  "Return entries from FILE's define-bun-lock-inputs table except EXCLUDE."
  (call-with-input-file file
    (lambda (port)
      (let loop ((syntax (read-syntax port)))
        (match (syntax->datum syntax)
          (('define-bun-lock-inputs 'lookup-bun-lock-inputs inputs ...)
           (remove (lambda (entry)
                     (and (pair? entry)
                          (eq? exclude (first entry))))
                   inputs))
          ((? eof-object?) '())
          (_ (loop (read-syntax port))))))))

(define (symbol-name<? a b)
  (string< (symbol->string a) (symbol->string b)))

(define* (update-bun-lock-inputs! file expression #:key group)
  (with-npm-archive-catalog file
    (lambda (register save)
      (write-bun-lock-inputs! file expression group register save))))

(define (write-bun-lock-inputs! file expression group register save)
  "Rewrite the generated catalog with one origin per distinct source."
  (let ((sources (make-hash-table))
        (old-sources (make-hash-table))
        (definitions '())
        (aliases '())
        (header '())
        (module #f)
        (entry-name (car (bun-lock-expression->entry expression))))
    (define (local-reference origin)
      (let* ((digest (bytevector->nix-base32-string
                      (sha256 (string->utf8 (object->string origin)))))
             (label (match (assoc-ref (cdr origin) 'file-name)
                      (((? string? file)) (basename file ".tgz"))
                      ((('git-file-name file _)) file)
                      (_ "npm-source")))
             (name (string->symbol
                    (string-append label "-" (substring digest 0 16)))))
        (when (and (hash-ref sources name)
                   (not (equal? origin (hash-ref sources name))))
          (error "conflicting Bun source identifier" name))
        (hash-set! sources name origin)
        name))
    (define (source-reference origin)
      (match origin
        (('origin ('method 'url-fetch) ('uri (? string? url)) ('file-name _)
                  ('sha256 ('base32 hash)))
         (let ((parts (and register (npm-registry-parts url))))
           (if parts
               (begin
                 (register (car parts) (cadr parts)
                           (string-append "sha256-"
                                          (base64-encode
                                           (nix-base32-string->bytevector hash))))
                 `(npm-archive ,@parts))
               (local-reference origin))))
        (_ (local-reference origin))))
    (define (rewrite form)
      (match form
        (('source ('origin fields ...))
         `(source ,(source-reference (cons 'origin fields))))
        (('source (? symbol? name))
         (let ((origin (hash-ref old-sources name)))
           (if origin `(source ,(source-reference origin)) form)))
        ((head . tail) (cons (rewrite head) (rewrite tail)))
        (_ form)))
    (call-with-input-file file
      (lambda (port)
        (let loop ()
          (when (memv (peek-char port) '(#\; #\newline))
            (set! header (cons (read-line port) header))
            (loop)))
        (let loop ((form (read port)))
          (match form
            ((? eof-object?) #t)
            (_
             (match form
               (('define-module _ ...) (set! module form))
               (('define name ('origin fields ...))
                (hash-set! old-sources name (cons 'origin fields)))
               (('define name _)
                (unless (eq? name entry-name)
                  (set! definitions (cons form definitions))))
               (('define-bun-lock-inputs _ entries ...)
                (set! aliases
                      (filter (match-lambda
                                ((key '=> target)
                                 (and (not (eq? key target)) (not (eq? key group)))))
                              entries)))
               (_ (error "unexpected Bun catalog form" form)))
             (loop (read port)))))))
    (set! definitions
          (map rewrite (sort (cons expression definitions)
                             (lambda (a b) (symbol-name<? (cadr a) (cadr b))))))
    (when (and group (not (eq? group entry-name)))
      (set! aliases (cons `(,group => ,entry-name) aliases)))
    (when (any (lambda (alias) (assq (car alias) (map cdr definitions))) aliases)
      (error "Bun group name conflicts with a snapshot"))
    (save)
    (with-atomic-file-output file
      (lambda (port)
        (define (emit form)
          (pretty-print-with-comments port form)
          (newline port)
          (newline port))
        (for-each (lambda (line) (display line port) (newline port))
                  (reverse header))
        (when module
          (emit (if (and register (not (member '(roquix npm-archive) module)))
                    (append module '(#:use-module (roquix npm-archive)))
                    module)))
        (for-each (lambda (name)
                    (emit `(define ,name ,(hash-ref sources name))))
                  (sort (hash-map->list (lambda (key value) key) sources)
                        symbol-name<?))
        (for-each emit definitions)
        (pretty-print-with-comments
         port `(define-bun-lock-inputs lookup-bun-lock-inputs
                 ,@(append (map bun-lock-expression->entry definitions)
                           (sort aliases (lambda (a b) (symbol-name<? (car a) (car b)))))))
        (newline port)))))
