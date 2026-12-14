(define-module (roquix build-system node)
  #:use-module (gnu packages textutils)
  #:use-module (gnu packages base)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages guile)
  #:use-module (gnu packages gnupg)
  #:use-module (gnu packages node)
  #:use-module ((roquix build-system bun) #:select (bun-workspace-installer))
  #:use-module (roquix packages npm-registry)
  #:use-module (guix build-system)
  #:use-module (guix build-system node)
  #:use-module (guix utils)
  #:use-module (guix download)
  #:use-module ((guix build-system cargo)
                #:select ((define-cargo-inputs . define-node-inputs)))
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix modules)
  #:use-module (ice-9 match)
  #:use-module (srfi srfi-1)
  #:re-export (define-node-inputs)
  #:export (%node-lock-build-system-modules node-lock-build-system node-inputs-phase node-built-file? npm-runtime-phase unpack-node-archive copy-node-runtime with-node-archive npm-source node-source node-inputs node-archive))

;; Guix verifies the archive using the imported digest. Git dependencies can
;; have a different URL for the source archive.
(define* (node-source locked-url sri #:optional (url locked-url) #:key (exclude '()))
  (prepare-node-source (url-archive url sri) locked-url exclude))

(define (prepare-node-source source locked-url exclude)
  (let ((url (origin-uri source)))
    (list locked-url (archive-integrity source)
          (computed-file
           (string-append (basename url) "-source.tgz")
           (with-imported-modules
               (source-module-closure '((guix build utils) (roquix build node-binaries))
                                      #:select? (lambda (name) (memq (car name) '(guix roquix))))
             #~(begin
                 (use-modules (guix build utils) (ice-9 ftw) (roquix build node-binaries))
                 (setenv "PATH" (string-append #+tar "/bin:" #+gzip "/bin"))
                 (mkdir "package")
                 (invoke "tar" "xf" #+source "--strip-components=1"
                         "--delay-directory-restore" "-C" "package")
                 ;; Some published tarballs give directories ordinary file modes.
                 (let visit ((directory "package"))
                   (let ((mode (stat:perms (lstat directory))))
                     (unless (= #o700 (logand mode #o700))
                       (chmod directory (logior mode #o700))))
                   (for-each (lambda (entry)
                               (let ((path (string-append directory "/" entry)))
                                 (when (eq? (stat:type (lstat path)) 'directory)
                                   (visit path))))
                             (scandir directory
                                      (lambda (entry) (not (member entry '("." "..")))))))
                 (with-directory-excursion "package"
                   (for-each delete-file-recursively '#$exclude)
                   (for-each delete-file
                             (find-files "." (lambda (file stat)
                                               (and (eq? 'regular (stat:type stat))
                                                    (compiled-code? file))))))
                 (invoke "tar" "--sort=name" "--mtime=@1" "--owner=0" "--group=0"
                         "--numeric-owner" "-czf" #$output "package")))))))

(define* (npm-source source #:optional version sri #:key (exclude '()))
  (let ((archive (if (origin? source) source
                     (url-archive (npm-archive-url source version) sri))))
    (prepare-node-source archive (origin-uri archive) exclude)))

(define-syntax with-node-archive
  (syntax-rules (@)
    ((_ entry (@ module recipe))
     (with-node-archive entry (module-ref (resolve-interface 'module) 'recipe)))
    ((_ entry recipe)
     (let ((result (delay recipe)))
       (list (car entry) (cadr entry) (delay (car (force result)))
             (delay (cdr (force result))))))))

(define* (node-sources group #:key (overrides '()) (module '(roquix packages node-packages)))
  (let ((lookup (module-ref (resolve-interface module) 'lookup-node-inputs)))
    (let ((entries (or (lookup group) (error "missing Node.js lock inputs" group))))
      (for-each (lambda (override)
                  (unless (assoc (car override) entries)
                    (error "unknown Node.js archive override" group (car override))))
                overrides)
      (map (lambda (entry)
             (let ((recipe (assoc-ref overrides (car entry))))
               (if recipe (with-node-archive entry recipe) entry)))
           entries))))

(define (node-archive group file)
  (match (filter (lambda (entry) (string=? (basename (car entry)) file))
                 (node-sources group))
    ((entry) (entry-archive entry))
    (_ (error "expected one matching Node.js archive" group file))))

(define (entry-archive entry)
  (let ((archive (caddr entry)))
    (if (promise? archive) (force archive) archive)))

(define* (node-built-file? group #:key (overrides '()) (module '(roquix packages node-packages)))
  "Return a predicate recognizing the verified compiled files provided for GROUP."
  (let ((sources (append-map (match-lambda
                               ((_ _ _ references) (force references))
                               ((_ _ _) '()))
                             (node-sources group #:module module #:overrides overrides))))
    (with-extensions (list guile-gcrypt)
      #~(let ((by-size (make-hash-table)))
          (for-each
           (lambda (file)
             (let ((st (stat file)))
               (when (eq? (stat:type st) 'regular)
                 (let ((size (stat:size st)))
                   (hashv-set! by-size size
                               (cons ((@ (gcrypt hash) file-sha256) file)
                                     (hashv-ref by-size size '())))))))
           (list #$@sources))
          (lambda (file)
            (let ((digests (hashv-ref by-size (stat:size (stat file)))))
              (and digests (member ((@ (gcrypt hash) file-sha256) file) digests))))))))

(define (workspace-installer-input group label installer)
  (list (list label (file-union (string-append (symbol->string group) "-node-input")
                                `(("libexec/install" ,installer))))))

(define* (bun-lock-inputs group #:key lockfile (label "node-install") (directory ".")
                          (install-flags '()) (command #~'()) (manager #~'("bun"))
                          (module '(roquix packages node-packages)))
  (let* ((lookup (module-ref (resolve-interface module) 'lookup-bun-lock-inputs))
         (packages (or (lookup group) (error "missing Bun lock inputs" group lockfile))))
    (workspace-installer-input
     group label (bun-workspace-installer group packages #:directory directory
                                          #:flags install-flags #:command command #:manager manager))))

(define* (node-inputs group #:key lockfile module #:allow-other-keys #:rest options)
  "Select the installer registered for GROUP. An explicit lockfile or custom
catalog can disambiguate groups that share a name."
  (define (bun-group?)
    ;; The catalog imports this module.  Resolve its interface on demand to
    ;; avoid reading an uninitialized @ binding during Home lowering.
    (let* ((catalog (resolve-interface '(roquix packages node-packages)))
           (bun ((module-ref catalog 'lookup-bun-lock-inputs) group)))
      (when (and bun ((module-ref catalog 'lookup-node-inputs) group))
        (error "ambiguous dependency group; specify its lockfile" group))
      bun))
  (if (or (member lockfile '("bun.lock" "bun.lockb"))
          (and (not lockfile) (not module) (bun-group?)))
      (apply bun-lock-inputs group options)
      (apply node-workspace-inputs group options)))

(define* (node-workspace-inputs group #:key (overrides '()) (module '(roquix packages node-packages))
                      (published-archives '())
                      (label "node-install") (directory ".") (command #~'())
                      (manager #~'()) (workspaces '()) (install-flags #~'()) lockfile omit-dev? resolve?)
  "Return native inputs for installing GROUP with the workspace's package manager.
The input named LABEL prepares the locked archives and executes its arguments."
  (define sources (node-sources group #:module module #:overrides overrides))
  (define archives
    (begin
      (for-each (lambda (url)
                  (unless (and (string-prefix? "https://registry.npmjs.org/" url)
                               (assoc url sources))
                    (error "unknown published npm archive" group url)))
                published-archives)
      (map (match-lambda
             ((url sri archive)
              (list url (if (member url published-archives)
                            (url-archive url sri) archive)))
             (entry (list (car entry) (entry-archive entry))))
           sources)))
  (define installer
    (program-file
     (string-append "install-" (symbol->string group) "-dependencies")
     (with-extensions (list guile-json-4)
       (with-imported-modules
           (cons '(roquix build node-lock)
                 (source-module-closure '((guix build utils))))
         #~(begin
             (use-modules (roquix build node-lock))
             (chdir #$directory)
             (install-offline-workspace
                    '#+archives #$lockfile #$omit-dev?
                    #+(file-append node "/bin/node")
                    #+(local-file (canonicalize-path (search-path %load-path "roquix/build/node-offline.cjs")))
                    #+(file-append node "/lib/node_modules/npm")
                    #:resolve? #$resolve? #:yq #+(file-append yq "/bin/yq") #:manager #$manager #:workspaces '#$workspaces #:flags #$install-flags
                    #:command (append #$command (cdr (command-line)))))))))
  (workspace-installer-input group label installer))

(define node-inputs-phase
  (with-imported-modules '((roquix build node-phases) (guix build utils))
    #~(@ (roquix build node-phases) install-node-inputs)))

(define* (npm-runtime-phase #:key (workspaces '()) prune? omit-optional?)
  "Prepare the runtime dependencies from the locally resolved npm lock before installation."
  (let ((arguments (append (list (if prune? "prune" "ci") "--omit=dev")
                           (if omit-optional? '("--omit=optional") '())
                           (append-map (lambda (name) (list "--workspace" name)) workspaces)
                           '("--offline" "--ignore-scripts" "--no-audit" "--no-fund"))))
    #~(lambda _ (apply invoke "npm" '#$arguments))))

(define unpack-node-archive
  (with-imported-modules '((guix build utils))
    #~(lambda (archive directory)
        ((@ (guix build utils) mkdir-p) directory)
        ((@ (guix build utils) invoke) "tar" "xf" archive "--strip-components=1"
         "-C" directory))))

(define copy-node-runtime
  (with-imported-modules '((guix build utils))
    #~(lambda* (source target #:key (log (current-output-port)))
        ((@ (guix build utils) copy-recursively) source target
         #:log log
         #:select? (lambda (file _)
                     (not (string=? (basename file) ".package-lock.json")))))))

(define %node-lock-build-system-modules
  (append '((roquix build node-lock-build-system) (roquix build node-phases))
          %node-build-system-modules))

(define* (lower-node-lock name #:key
                          (modules '((roquix build node-lock-build-system)
                                     (guix build utils)))
                          (imported-modules %node-lock-build-system-modules)
                          #:allow-other-keys #:rest arguments)
  (apply (build-system-lower node-build-system) name
         #:modules modules #:imported-modules imported-modules
         (strip-keyword-arguments '(#:modules #:imported-modules) arguments)))

(define node-lock-build-system
  (build-system
    (name 'node-lock)
    (description "Node build system for locked npm and pnpm workspaces")
    (lower lower-node-lock)))
