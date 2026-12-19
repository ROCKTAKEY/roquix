;; Run with guix shell yq -- guix repl -L channel -- tests/node-lock-inputs.scm
(use-modules (guix scripts import node-lock) (guix import node-lock) (roquix build node-lock)
             (guix tests) (guix build utils) (gcrypt hash) (guix base32) (guix utils) (guix base64) (rnrs bytevectors)
             (ice-9 match) (ice-9 regex) (ice-9 textual-ports) (srfi srfi-64))

(define contents (string->utf8 "fixture tarball"))
(define (fetch-fixture url) (open-input-string "fixture tarball"))
(define digest (string-append "sha512-" (base64-encode (bytevector-hash contents (hash-algorithm sha512)))))
(define guix-hash `(content-hash ,(bytevector->nix-base32-string (sha256 contents)) sha256))
(define url "https://registry.npmjs.org/a/-/a-1.0.0.tgz")

(test-begin "node-lock")
(define runner (test-runner-current))
(call-with-temporary-directory
 (lambda (dir)
   (let ((npm (string-append dir "/package-lock.json"))
         (yarn (string-append dir "/yarn.lock"))
         (pnpm (string-append dir "/pnpm-lock.yaml"))
         (catalog (string-append dir "/catalog")))
     ;; pnpm peer snapshots can exceed YAML's 1,024-character implicit key limit.
     (define snapshot (string-append "a@1.0.0(" (make-string 1024 #\p) "@2)"))
     (define (contents file) (call-with-input-file file get-string-all))
     (call-with-output-file npm
       (lambda (p)
         (format p "{\"lockfileVersion\":3,\"packages\":{\"node_modules/a\":{\"resolved\":~s,\"integrity\":~s},\"local\":{\"link\":true,\"resolved\":\"packages/local\"}}}" url digest)))
     (call-with-output-file pnpm
       (lambda (p)
         (format p "---\nlockfileVersion: '9.0'\nimporters: {'.': {packageManagerDependencies: {}}}\n---\nlockfileVersion: '9.0'\nimporters: {app: {dependencies: {alias: {version: '~a'}}}}\npackages: {'a@1.0.0': {resolution: {integrity: ~s}}, 'unused@0': {resolution: {}}}\nsnapshots:\n  ? '~a'\n  : {}\n  unused@0: {}\n" snapshot digest snapshot)))
     (let ((expressions (node-lock->expressions npm #:fetch-url fetch-fixture)))
       (test-error "rejects a tampered tarball" #t
         (node-lock->expressions npm #:fetch-url (lambda (_) (open-input-string "wrong"))))
       (test-equal "ignore links and unreachable snapshots" expressions (node-lock->expressions pnpm #:fetch-url fetch-fixture))
       (call-with-output-file yarn
         (lambda (p)
           (format p "# yarn lockfile v1\n\n\"a@^1\", a@1.0.0:\n  version \"1.0.0\"\n  resolved \"https://registry.yarnpkg.com/a/-/a-1.0.0.tgz#0123456789012345678901234567890123456789\"\n  integrity ~a\n  dependencies:\n    resolved \"^1\"\n" digest)))
       (test-equal "Yarn Classic shares the npm registry archive"
         expressions (node-lock->expressions yarn #:fetch-url fetch-fixture))
       (test-error "Yarn Classic has no dev-only lock metadata" #t
         (node-lock->expressions yarn #:omit-dev? #t))
       (test-equal "CLI accepts separate long option arguments"
                   `((define npm-a-1.0.0 ,(car expressions)))
                   (mock ((guix http-client) http-fetch fetch-fixture)
                     (guix-import-node-lock "--only" url "--lockfile" pnpm "app")))
       (test-equal "registry origin" `((npm-source "a" "1.0.0" ,guix-hash)) expressions)
       (call-with-output-file pnpm
         (lambda (p)
           (format p "lockfileVersion: '9.0'\nimporters: {'.': {packageManagerDependencies: {}, devDependencies: {a: {version: 1.0.0}}}}\npackages: {'a@1.0.0': {resolution: {integrity: ~s}}}\nsnapshots: {'a@1.0.0': {}}\n" digest)))
       (test-equal "manager metadata does not hide ordinary dependencies"
         expressions (node-lock->expressions pnpm #:fetch-url fetch-fixture))
       (test-equal "production pnpm roots exclude dev-only archives"
         '() (node-lock->expressions pnpm #:fetch-url fetch-fixture #:omit-dev? #t))
       (insert-node-inputs! catalog "npm" expressions)
       (insert-node-inputs! catalog "pnpm" expressions)
       (substitute* catalog
         (("^\\(define npm-a-1" prefix)
          (string-append ";; WARNING: fixture archive\n" prefix)))
       (let ((before (contents catalog)))
         (test-equal "both groups share the source with exclusions"
           2 (length (list-matches "\\(list npm-a-1\\.0\\.0\\)" before)))
         (test-equal "unlisted archives have no exclusion"
           0 (length (list-matches "#:exclude" before)))
         (insert-node-inputs! catalog "npm" expressions)
         (test-equal "stable regeneration" before (contents catalog))
         (test-error "unknown selection" #t (node-lock->expressions pnpm #:fetch-url fetch-fixture #:only '("missing")))
         (test-equal "failed import preserves catalog" before (contents catalog)))
       (insert-node-inputs! catalog "npm" '())
       (test-assert "keep shared dependency" (string-contains (contents catalog) "(define npm-a-1.0.0"))
       (insert-node-inputs! catalog "pnpm" '())
       (test-assert "prune last reference" (not (string-contains (contents catalog) "(define npm-a-1.0.0")))
       (test-assert "prune warning with the last reference"
         (not (string-contains (contents catalog) ";; WARNING: fixture archive")))
       (insert-node-inputs! catalog "pnpm" #f)
       (test-assert "delete empty group" (not (string-contains (contents catalog) "(pnpm =>")))
       (let ((watcher `((npm-source "@parcel/watcher" "2.5.6" ,guix-hash))))
         (insert-node-inputs! catalog "orca" watcher)
         (insert-node-inputs! catalog "another-app" watcher)
         (let ((result (contents catalog)))
           (test-equal "both groups share one watcher recipe" 1
                       (length (list-matches "with-node-archive" result)))
           (test-equal "both groups list the common dependency" 2
                        (length (list-matches "[(]list built-npm-parcel[+]watcher-2[.]5[.]6[)]" result)))
           (insert-node-inputs! catalog "orca" watcher)
           (test-equal "reimport preserves the recipe reference" result (contents catalog))))))))
(test-end "node-lock")
(exit (zero? (test-runner-fail-count runner)))
