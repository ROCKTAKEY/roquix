(define-module (roquix packages guix-extensions)
  #:use-module (gnu packages textutils)
  #:use-module (guix gexp)
  #:use-module (roquix guix-extension))

(define-public guix-import-node-lock
  (guix-extension
   "import-node-lock" "Import npm, pnpm and Yarn Classic lockfiles"
   "This Guix extension generates dependency definitions from Node lockfiles
and updates groups in a shared roquix catalog."
   #:substitutions
   (list #~(("\"yq\"") (object->string #$(file-append yq "/bin/yq"))))))
