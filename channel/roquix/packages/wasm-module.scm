;;; Betteroffice WASM build configuration consumed by node-sources.scm.
;;; Each record ties a Cargo crate and its features to the binding filename and
;;; location expected by the TypeScript sources. The constructor checks identifiers
;;; and relative destination components before they enter build commands and paths.

(define-module (roquix packages wasm-module)
  #:use-module (ice-9 regex)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-9)
  #:export (wasm-module wasm-module? wasm-module-crate wasm-module-stem
            wasm-module-destination wasm-module-features
            wasm-module-artifact wasm-module-default-features?))

(define-record-type <wasm-module>
  (%make-wasm-module crate stem destination features artifact default-features?)
  wasm-module?
  (crate wasm-module-crate)
  (stem wasm-module-stem)
  (destination wasm-module-destination)
  (features wasm-module-features)
  (artifact wasm-module-artifact)
  (default-features? wasm-module-default-features?))

(define (identifier? value)
  (and (string? value) (string-match "^[A-Za-z0-9_-]+$" value) #t))

(define* (wasm-module #:key crate stem destination (features '())
                      (artifact stem) (default-features? #t))
  (unless (and (identifier? crate)
               (identifier? stem)
               (identifier? artifact) (boolean? default-features?)
               (string? destination)
               (every identifier? (string-split destination #\/))
               (list? features)
               (every identifier? features))
    (error "Invalid Cargo/WASM binding configuration"
           crate stem destination features artifact default-features?))
  (%make-wasm-module crate stem destination features artifact default-features?))
