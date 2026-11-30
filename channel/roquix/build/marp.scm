(define-module (roquix build marp)
  #:use-module (guix build utils)
  #:use-module (ice-9 regex)
  #:use-module (ice-9 textual-ports)
  #:use-module (roquix build node-binaries)
  #:export (check-marp-build-inputs))

(define %base64-wasm
  (make-regexp "AGFzbQ[A-Za-z0-9+/=]{6,}"))

(define* (check-marp-build-inputs directory #:optional (source-built? (const #f)))
  (for-each
   (lambda (file)
     (unless (source-built? file)
       (when (or (compiled-code? file)
                 (and (string-match "\\.(js|cjs|mjs|map)$" file)
                      (regexp-exec %base64-wasm (call-with-input-file file get-string-all))))
         (error "Unexpected prebuilt code in Marp dependency" file))))
   (find-files directory (lambda (file stat) (eq? 'regular (stat:type stat))))))
