(define-module (roquix npm-archive)
  #:use-module (guix base64)
  #:use-module (guix download)
  #:use-module (guix packages)
  #:use-module (ice-9 match)
  #:use-module (srfi srfi-1)
  #:export (npm-registry-parts npm-archive-url npm-archive-integrity
            npm-archive url-archive))

(define (npm-registry-parts url)
  (match (string-split url #\/)
    (("https:" "" "registry.npmjs.org" parts ... "-" archive)
     (and (pair? parts)
          (let ((prefix (string-append (last parts) "-")))
            (and (string-prefix? prefix archive) (string-suffix? ".tgz" archive)
                 (list (string-join parts "/")
                       (substring archive (string-length prefix)
                                  (- (string-length archive) 4)))))))
    (_ #f)))

(define (npm-archive-url name version)
  (string-append "https://registry.npmjs.org/" name "/-/"
                 (basename name) "-" version ".tgz"))

(define archive-hashes
  (delay
    (let ((table (make-hash-table)))
      (for-each (match-lambda
                  ((name version integrity)
                   (hash-set! table (list name version) integrity)))
                (@ (roquix packages npm-archives) %npm-archive-hashes))
      table)))

(define (npm-archive-integrity name version)
  (or (hash-ref (force archive-hashes) (list name version))
      (error "unknown npm archive" name version)))

(define (url-archive url sri)
  (let ((digest (base64-decode (substring sri 7))))
    (origin
      (method url-fetch)
      (uri url)
      (file-name (and (not (string-suffix? ".tgz" url))
                      (string-append (basename url) ".tgz")))
      (hash (match (substring sri 0 6)
              ("sha512" (content-hash digest sha512))
              ("sha256" (content-hash digest sha256)))))))

(define (npm-archive name version)
  (url-archive (npm-archive-url name version)
               (npm-archive-integrity name version)))
