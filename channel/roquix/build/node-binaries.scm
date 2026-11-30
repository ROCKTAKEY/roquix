(define-module (roquix build node-binaries)
  #:use-module (guix build utils)
  #:use-module (srfi srfi-1)
  #:export (compiled-code?))

(define mz-file?
  (file-header-match #vu8(#x4d #x5a)))

(define wasm-file?
  (file-header-match #vu8(#x00 #x61 #x73 #x6d)))

(define thin-archive-file?
  (file-header-match #vu8(#x21 #x3c #x74 #x68 #x69 #x6e #x3e #x0a)))

(define llvm-bitcode-file?
  (let ((raw? (file-header-match #vu8(#x42 #x43 #xc0 #xde)))
        (wrapped? (file-header-match #vu8(#xde #xc0 #x17 #x0b))))
    (lambda (file) (or (raw? file) (wrapped? file)))))

(define mach-o-file?
  ;; Cover both byte orders of 32/64-bit Mach-O and universal binaries.
  (let ((predicates
         (map file-header-match
              '(#vu8(#xfe #xed #xfa #xce) #vu8(#xce #xfa #xed #xfe)
                #vu8(#xfe #xed #xfa #xcf) #vu8(#xcf #xfa #xed #xfe)
                #vu8(#xca #xfe #xba #xbe) #vu8(#xbe #xba #xfe #xca)
                #vu8(#xca #xfe #xba #xbf) #vu8(#xbf #xba #xfe #xca)))))
    (lambda (file)
      (any (lambda (predicate) (predicate file)) predicates))))

(define (compiled-code? file)
  ;; npm archives include extensionless executables as well as Node addons.
  (or (elf-file? file) (mz-file? file) (mach-o-file? file)
      (ar-file? file) (thin-archive-file? file)
      (llvm-bitcode-file? file) (wasm-file? file)))
