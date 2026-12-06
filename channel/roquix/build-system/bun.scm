(define-module (roquix build-system bun)
  #:use-module (guix build-system)
  #:use-module (guix build-system gnu)
  #:use-module (guix gexp)
  #:use-module (guix monads)
  #:use-module (guix packages)
  #:use-module (ice-9 format)
  #:use-module (ice-9 regex)
  #:use-module (rnrs bytevectors)
  #:use-module (guix git-download)
  #:use-module (gnu packages guile)
  #:use-module (roquix packages npm-registry)
  #:use-module (ice-9 match)
  #:use-module (guix records)
  #:use-module (guix search-paths)
  #:use-module (guix store)
  #:use-module (guix utils)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages compression)
  #:export (%bun-build-system-modules %bun-node-modules-build-system-modules
                                      bun-build
                                      bun-build-system
                                      define-bun-lock-inputs
                                      bun-node-modules
                                      bun-workspace-installer
                                      bun-node-modules-from-layout
                                      bun-lock-package
                                      bun-lock-package-name))

(define %bun-json-modules
  '((json)
    (json builder)
    (json parser)
    (json record)))

(define %bun-common-build-modules
  `((guix build copy-build-system)
    (guix build union)
    ,@%default-gnu-imported-modules))

(define %bun-node-modules-build-system-modules
  `(,@%bun-json-modules (roquix build bun-build-system)
    ,@%bun-common-build-modules))

(define %bun-build-system-modules
  `(,@%bun-json-modules (roquix build bun-build-system)
    (roquix build bun-build-system jsonc)
    (roquix build bun-build-system workspaces) (roquix build node-phases)
    (roquix build bun-application)
    ,@%bun-common-build-modules))

(define (default-bun)
  "Return the default Bun package, resolved lazily."
  (let ((module (resolve-interface '(roquix packages bun))))
    (module-ref module
                'bun)))

(define-record-type* <bun-lock-package> bun-lock-package make-bun-lock-package
  bun-lock-package?
  (name bun-lock-package-name)
  (version bun-lock-package-version)
  (cache-directory bun-lock-package-cache-directory)
  (install-paths bun-lock-package-install-paths
                 (default '()))
  (source-kind bun-lock-package-source-kind
               (default 'tarball))
  (source bun-lock-package-source))

(define-syntax define-bun-lock-inputs
  (syntax-rules (=>)
    ((_ lookup inputs ...)
     (define lookup
       (let ((table (make-hash-table)))
         (letrec-syntax ((record
                          (syntax-rules (=>)
                            ((_) #t)
                            ((_ (name => packages) rest (... ...))
                             (begin
                               (hashq-set! table 'name packages)
                               (record rest (... ...)))))))
           (record inputs ...)
           (lambda (name)
             "Return the bun-lock-package list registered for NAME."
             (hashq-ref table name))))))))

;; Bun's package cache uses the legacy Wyhash11 of semver prerelease and
;; build identifiers (PackageManagerDirectories.zig and src/wyhash/wyhash.zig).
(define (bun-version-tag-hash tag)
  (define bytes (string->utf8 tag))
  (define size (bytevector-length bytes))
  (define tail-key #x1d8e4e27c47d124f)
  (define (mix a b)
    (let ((product (* a b)))
      (logxor (modulo product (expt 2 64)) (quotient product (expt 2 64)))))
  (define (word offset count)
    (let loop ((i (- count 1)) (value 0))
      (if (negative? i) value
          (loop (- i 1) (+ (* value 256) (bytevector-u8-ref bytes (+ offset i)))))))
  (define (tail-word offset count)
    (let loop ((offset offset) (left count) (value 0))
      (if (zero? left) value
          (let ((width (cond ((>= left 4) 4) ((>= left 2) 2) (else 1))))
            (loop (+ offset width) (- left width)
                  (logior (ash value (* 8 width)) (word offset width)))))))
  (define (block offset count seed prime-a prime-b)
    (mix (logxor seed prime-a (tail-word offset (min count 8)))
         (logxor seed prime-b (if (> count 8) (tail-word (+ offset 8) (- count 8)) tail-key))))
  (define (round32 offset seed)
    (logxor (mix (logxor seed #xa0761d6478bd642f (word offset 8))
                 (logxor seed #xe7037ed1a0b428db (word (+ offset 8) 8)))
            (mix (logxor seed #x8ebc6af09c88c6e3 (word (+ offset 16) 8))
                 (logxor seed #x589965cc75374cc3 (word (+ offset 24) 8)))))
  (let loop ((offset 0) (seed 0))
    (let ((left (- size offset)))
      (if (>= left 32)
          (loop (+ offset 32) (round32 offset seed))
          (let ((last (if (zero? left) seed
                          (block offset (min left 16) seed #xa0761d6478bd642f #xe7037ed1a0b428db))))
            (mix tail-key
                 (logxor size last
                         (if (> left 16)
                             (block (+ offset 16) (- left 16) seed #x8ebc6af09c88c6e3 #x589965cc75374cc3)
                             0))))))))

(define (registry-cache-name url)
  (match (and (string? url) (npm-registry-parts url))
    ((name version)
     (let ((match (string-match "^([0-9]+[.][0-9]+[.][0-9]+)(-([^+]+))?([+](.+))?$" version)))
       (define (tag index prefix uppercase?)
         (let ((value (match:substring match index)))
           (if value
               (let ((hash (format #f "~16,'0x" (bun-version-tag-hash value))))
                 (string-append prefix (if uppercase? (string-upcase hash) hash)))
               "")))
       (string-append name "@" (match:substring match 1) (tag 3 "-" #f) (tag 5 "+" #t) "@@@1")))
    (_ #f)))

(define (bun-cache-entry input)
  (match input
    ((? bun-lock-package? package)
     (list (bun-lock-package-cache-directory package)
           (bun-lock-package-source-kind package) (bun-lock-package-source package)))
    (((? string? cache) source)
     (list cache (if (git-reference? (origin-uri source)) 'directory 'tarball) source))
    ((? origin? source)
     (list (or (registry-cache-name (origin-uri source))
               (error "missing Bun cache directory" source))
           'tarball source))))

(define* (bun-workspace-installer group packages #:key (directory ".") (flags '())
                                  (manager #~'("bun")) (command #~'()))
  (let ((entries (map bun-cache-entry packages)))
    (program-file
     (string-append "install-" (symbol->string group) "-dependencies")
     (with-extensions (list guile-json-4)
       (with-imported-modules %bun-node-modules-build-system-modules
         #~(begin
             (use-modules (roquix build bun-build-system) (guix build utils))
             (chdir #$directory)
             ((@@ (roquix build bun-build-system) populate-npm-cache) #:inputs (list (cons "tar" #+tar))
                                 #:npm-archives (list #$@(map caddr entries))
                                 #:npm-source-kinds '#$(map cadr entries)
                                 #:npm-cache-directories '#$(map car entries))
             (let ((args (append #$command (cdr (command-line)))))
               (apply invoke (if (pair? args) args
                                 (append #$manager
                                         '("install" "--offline" "--frozen-lockfile"
                                           "--ignore-scripts" "--no-progress")
                                         '#$flags))))))))))

(define* (bun-node-modules source
                           lock-packages
                           #:key (name "bun-node-modules")
                           (bun (default-bun))
                           (install-flags '())
                           (frozen-lockfile? #t)
                           (ignore-scripts? #t)
                           (phases '(@ (roquix build bun-build-system)
                                       %standard-bun-node-modules-phases)))
  "Return a normal derivation that builds node_modules from LOCK-PACKAGES.

INSTALL-FLAGS are passed to `bun install'.  FROZEN-LOCKFILE? and
IGNORE-SCRIPTS? default to true so dependency resolution cannot update the
lockfile or execute package lifecycle scripts.  Every lockfile package source
is a separately authenticated origin and no network access is available to the
resulting derivation."
  (let* ((entries (map bun-cache-entry lock-packages))
         (archives (map caddr entries))
         (cache-directories (map car entries))
         (source-kinds (map cadr entries))
        (phase-expression (if (pair? phases)
                              (sexp->gexp phases) phases))
        (flags (append install-flags
                       (if frozen-lockfile?
                           '("--frozen-lockfile")
                           '())
                       (if ignore-scripts?
                           '("--ignore-scripts")
                           '())
                       '("--no-progress"))))
    (with-imported-modules %bun-node-modules-build-system-modules
                           (computed-file name
                                          #~(begin
                                              (use-modules (roquix build
                                                            bun-build-system)
                                                           (guix build utils))
                                              (setenv "PATH"
                                                      (string-append #+bash-minimal
                                                                     "/bin:"
                                                                     #+coreutils
                                                                     "/bin:"
                                                                     #+findutils
                                                                     "/bin:"
                                                                     #+gzip
                                                                     "/bin:"
                                                                     #+tar
                                                                     "/bin"))
                                              (bun-node-modules-build #:source #+source
                                                                      #:outputs
                                                                      (list (cons
                                                                             "out"
                                                                             #$output))
                                                                      #:inputs
                                                                      (list (cons
                                                                             "bun"
                                                                             #+bun)
                                                                            (cons
                                                                             "coreutils"
                                                                             #+coreutils)
                                                                            (cons
                                                                             "findutils"
                                                                             #+findutils)
                                                                            (cons
                                                                             "gzip"
                                                                             #+gzip)
                                                                            (cons
                                                                             "tar"
                                                                             #+tar))
                                                                      #:npm-archives
                                                                      (list #$@archives)
                                                                      #:npm-cache-directories '#$cache-directories
                                                                      #:npm-source-kinds '#$source-kinds
                                                                      #:install-flags '#$flags
                                                                      #:phases #$phase-expression))
                                          #:local-build? #t))))

(define* (bun-node-modules-from-layout lock-packages
                                       #:key (name "bun-node-modules-layout")
                                       (native-files 'keep))
  "Materialize the lock-derived install paths in LOCK-PACKAGES.

NATIVE-FILES is one of `keep', `delete', or `reject'.  This entry point exists
for a source-bootstrap stage that cannot invoke Bun before Bun itself exists."
  (unless (memq native-files
                '(keep delete reject))
    (error "invalid native file policy" native-files))
  (let ((sources (map bun-lock-package-source lock-packages))
        (install-paths (map bun-lock-package-install-paths lock-packages))
        (source-kinds (map bun-lock-package-source-kind lock-packages)))
    (with-imported-modules %bun-node-modules-build-system-modules
                           (computed-file name
                                          #~(begin
                                              (use-modules (roquix build
                                                            bun-build-system)
                                                           (guix build utils))
                                              (setenv "PATH"
                                                      (string-append #+bash-minimal
                                                                     "/bin:"
                                                                     #+coreutils
                                                                     "/bin:"
                                                                     #+gzip
                                                                     "/bin:"
                                                                     #+tar
                                                                     "/bin"))
                                              (bun-node-modules-layout-build
                                                                             #:outputs
                                                                             (list
                                                                              (cons
                                                                               "out"
                                                                               #$output))
                                                                             #:inputs
                                                                             (list
                                                                              (cons
                                                                               "coreutils"
                                                                               #+coreutils)

                                                                              (cons
                                                                               "gzip"
                                                                               #+gzip)

                                                                              (cons
                                                                               "tar"
                                                                               #+tar))
                                                                             #:npm-sources
                                                                             (list #$@sources)
                                                                             #:npm-install-paths '#$install-paths
                                                                             #:npm-source-kinds '#$source-kinds
                                                                             #:native-files '#$native-files))
                                          #:local-build? #t))))

(define* (lower name
                #:key source
                inputs
                native-inputs
                outputs
                system
                target
                (bun (default-bun))
                node-modules
                (node-modules-input "node_modules")
                #:allow-other-keys #:rest arguments)
  "Return a bag for NAME built with BUN and optional NODE-MODULES."
  (define private-keywords
    '(#:target #:bun #:node-modules #:inputs #:native-inputs))

  (and (not target)
       (bag (name name)
            (system system)
            (host-inputs `(,@(if source
                                 `(("source" ,source))
                                 '()) ,@inputs
                           ,@(standard-packages)))
            (build-inputs `(,@(if node-modules
                                  `((,node-modules-input ,node-modules))
                                  '()) ("bun" ,bun)
                            ,@native-inputs))
            (outputs outputs)
            (build bun-build)
            (arguments (strip-keyword-arguments private-keywords arguments)))))

(define* (bun-build name
                    inputs
                    #:key guile
                    source
                    (outputs '("out"))
                    (build-command ''("run" "build"))
                    (test-command ''("test"))
                    (install-plan #f)
                    (node-modules-input "node_modules")
                    (search-paths '())
                    (tests? #t)
                    (validate-runpath? #t)
                    (patch-shebangs? #t)
                    (strip-binaries? #t)
                    (strip-flags %strip-flags)
                    (strip-directories %strip-directories)
                    (phases '(@ (roquix build bun-application) %standard-phases))
                    (system (%current-system))
                    (target #f)
                    (substitutable? #t)
                    allowed-references
                    disallowed-references
                    (imported-modules %bun-build-system-modules)
                    (modules '((roquix build bun-application) (guix build utils))))
  "Build SOURCE with Bun and INPUTS."
  (define builder
    (with-imported-modules imported-modules
                           #~(begin
                               (use-modules #$@modules)

                               #$(with-build-variables inputs outputs
                                                       #~(bun-build #:source #+source
                                                          #:system #$system
                                                          #:outputs %outputs
                                                          #:inputs
                                                          %build-inputs
                                                          #:build-command #$(if
                                                                             (pair?
                                                                              build-command)
                                                                             (sexp->gexp
                                                                              build-command)
                                                                             build-command)
                                                          #:test-command #$(if
                                                                            (pair?
                                                                             test-command)
                                                                            (sexp->gexp
                                                                             test-command)
                                                                            test-command)
                                                          #:install-plan #$(if
                                                                            (pair?
                                                                             install-plan)
                                                                            (sexp->gexp
                                                                             install-plan)
                                                                            install-plan)
                                                          #:node-modules-input #$node-modules-input
                                                          #:search-paths '#$(sexp->gexp
                                                                             (map
                                                                              search-path-specification->sexp
                                                                              search-paths))
                                                          #:phases #$(if (pair?
                                                                          phases)
                                                                      (sexp->gexp
                                                                       phases)
                                                                      phases)
                                                          #:tests? #$tests?
                                                          #:validate-runpath? #$validate-runpath?
                                                          #:patch-shebangs? #$patch-shebangs?
                                                          #:strip-binaries? #$strip-binaries?
                                                          #:strip-flags #$strip-flags
                                                          #:strip-directories #$strip-directories)))))

  (mlet %store-monad
        ((guile (package->derivation (or guile
                                         (default-guile)) system
                                     #:graft? #f)))
        (gexp->derivation name
                          builder
                          #:system system
                          #:target #f
                          #:graft? #f
                          #:substitutable? substitutable?
                          #:allowed-references allowed-references
                          #:disallowed-references disallowed-references
                          #:guile-for-build guile)))

(define bun-build-system
  (build-system (name 'bun)
                (description "Build system for Bun applications")
                (lower lower)))
