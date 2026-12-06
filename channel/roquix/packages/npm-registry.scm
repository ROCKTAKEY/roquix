(define-module (roquix packages npm-registry)
  #:use-module (guix base32)
  #:use-module (guix base64)
  #:use-module (guix download)
  #:use-module (guix packages)
  #:use-module (ice-9 match)
  #:use-module (srfi srfi-1)
  #:export (npm-registry-parts npm-archive-url
            archive-integrity npm-archive url-archive))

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

(define (url-archive url digest)
  (origin
    (method url-fetch)
    (uri url)
    (file-name (and (not (string-suffix? ".tgz" url))
                    (string-append (basename url) ".tgz")))
    (hash (if (string? digest)
              ;; Older Node source definitions supply an SRI string.
              (match (string-split digest #\-)
                (("sha512" value) (content-hash (base64-decode value) sha512))
                (("sha256" value) (content-hash (base64-decode value) sha256)))
              digest))))

(define (npm-archive name version digest)
  (url-archive (npm-archive-url name version)
               (if (string? digest)
                   (content-hash (nix-base32-string->bytevector digest) sha256)
                   digest)))

(define (archive-integrity archive)
  (let ((hash (origin-hash archive)))
    (string-append (symbol->string (content-hash-algorithm hash)) "-"
                   (base64-encode (content-hash-value hash)))))
