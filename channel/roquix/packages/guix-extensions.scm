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

(define-public guix-import-bun
  (guix-extension
   "import-bun" "Import Bun lockfiles"
   "This Guix extension generates authenticated dependency definitions from
Bun lockfiles and updates roquix input groups."))

(define-public guix-audit-channel
  (guix-extension
   "audit-channel" "Audit roquix packages and registry inputs"
   "This Guix extension checks roquix packages against Guix CVE data and
registry dependencies against OSV."))

(define-public guix-audit-registry-inputs
  (guix-extension
   "audit-registry-inputs" "Audit roquix registry inputs"
   "This Guix extension lists registry inputs and checks npm and crates.io
dependencies against OSV."))

(define-public guix-prune-registry-inputs
  (guix-extension
   "prune-registry-inputs" "Prune unused roquix registry inputs"
   "This Guix extension finds and removes unused registry definitions in a
roquix checkout."))
