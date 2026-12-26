(define-module (roquix build node-lock)
  #:use-module (guix build utils)
  #:use-module (ice-9 match)
  #:use-module (ice-9 popen)
  #:use-module (ice-9 rdelim)
  #:use-module (ice-9 regex)
  #:use-module (json)
  #:use-module (srfi srfi-1)
  #:export (read-node-lock for-each-node-archive install-offline-workspace))

(define (read-yarn-classic-lock file)
  ;; Only top-level stanza fields describe the archive. Dependency selectors
  ;; can also be named "resolved" or "integrity" at a deeper indentation.
  (call-with-input-file file
    (lambda (port)
      (let loop ((header? #f) (entries '()) (entry '()))
        (let* ((raw (read-line port))
               (line (if (string? raw) (string-trim-right raw #\return) raw)))
          (cond
           ((eof-object? line)
            (unless header? (error "expected a Yarn Classic v1 lockfile" file))
            (cons entry entries))
           ((string=? line "# yarn lockfile v1") (loop #t entries entry))
           ((or (string-null? line) (string-prefix? "#" line))
            (loop header? entries entry))
           ((not (char-whitespace? (string-ref line 0)))
            (loop header? (cons entry entries) '()))
           ((string-match "^  (resolved|integrity) (.+)$" line)
            => (lambda (m)
                 (let ((value (match:substring m 2)))
                   (loop header? entries
                         (acons (match:substring m 1)
                                (if (string-prefix? "\"" value)
                                    (json-string->scm value) value)
                                entry)))))
           (else (loop header? entries entry))))))))

(define (yarn-archive-url resolved)
  (let ((url (car (string-split resolved #\#))))
    (cond
     ((string-prefix? "https://registry.yarnpkg.com/" url)
      (string-append "https://registry.npmjs.org/"
                     (substring url (string-length "https://registry.yarnpkg.com/"))))
     ((string-match "^(https://|git[+]https://|git[+]ssh://git@)github[.]com/([^/#]+/[^/#]+)#([0-9a-f]{40})$" resolved)
      => (lambda (m)
           (let ((repo (match:substring m 2)))
             (string-append "git+ssh://git@github.com/" repo
                            (if (string-suffix? ".git" repo) "" ".git")
                            "#" (match:substring m 3)))))
     (else url))))

(define (read-node-lock file yq)
  (cond
   ((string=? (basename file) "yarn.lock")
    (list (list (cons "lockfileVersion" "yarn-v1")
                (cons "entries" (read-yarn-classic-lock file)))))
   ((string-suffix? ".json" file)
      (list (call-with-input-file file (lambda (port) (json->scm port #:ordered #t)))))
      ;; One compact JSON object per YAML document.  Keep empty mappings,
      ;; sequences and scalar types distinct when passing them to guile-json.
   (else
      (let ((port (open-pipe* OPEN_READ yq "-o=json" "-I=0" "." file)))
        (dynamic-wind
          (const #t)
          (lambda ()
            (let loop ((docs '()))
              (let ((line (read-line port)))
                (if (eof-object? line) (reverse docs)
                    (loop (cons (json-string->scm line #:ordered #t) docs))))))
          (lambda ()
            (unless (zero? (close-pipe port)) (error "invalid YAML" file))))))))

(define (object-ref object key)
  (or (assoc-ref object key) (error "missing lockfile field" key)))

(define (index entries)
  (let ((table (make-hash-table)))
    (for-each (match-lambda ((key . value) (hash-set! table key value))) entries)
    table))

(define* (for-each-node-archive doc proc #:key omit-dev?)
  ;; PROC receives the archive record, the URL field to rewrite and its URL.
  (define (npm entries legacy?)
    (for-each
     (match-lambda
       ((name . entry)
        (let ((url (assoc-ref entry "resolved")))
          (when (and url (not (assoc-ref entry "link")) (not (string-prefix? "file:" url)))
            (proc entry "resolved" url)))
        (when legacy? (npm (or (assoc-ref entry "dependencies") '()) #t))))
     entries))
  (define (pnpm importers)
    (let ((snapshots (index (or (assoc-ref doc "snapshots") '())))
          (packages (index (or (assoc-ref doc "packages") '())))
          (seen (make-hash-table))
          (visited (make-hash-table)))
      (define (dependencies object fields root?)
        (for-each
         (lambda (field)
           (for-each (match-lambda
                       ((name . pin)
                        (visit name (if root? (object-ref pin "version") pin))))
                     (or (assoc-ref object field) '())))
         fields))
      (define (visit name version)
        (unless (string-prefix? "link:" version)
          (let* ((full (string-append name "@" version))
                 (key (if (hash-ref snapshots full) full version))
                 (base (car (string-split key #\())))
            (unless (hash-ref visited key)
              (hash-set! visited key #t)
              (dependencies (or (hash-ref snapshots key) (error "missing snapshot" key))
                            '("dependencies" "optionalDependencies") #f))
            (unless (hash-ref seen base)
              (hash-set! seen base #t)
              (let* ((resolution (object-ref (hash-ref packages base) "resolution"))
                     (at (string-rindex base #\@))
                     (name (substring base 0 at))
                     (url (or (assoc-ref resolution "tarball")
                              (string-append "https://registry.npmjs.org/" name "/-/"
                                             (basename name) "-" (substring base (1+ at)) ".tgz"))))
                (unless (or (assoc-ref resolution "directory") (string-prefix? "file:" url))
                  (proc resolution "tarball" url)))))))
      (for-each (match-lambda
                  ((_ . root)
                   (dependencies root (if omit-dev? '("dependencies" "optionalDependencies")
                                          '("dependencies" "devDependencies" "optionalDependencies")) #t)))
                importers)))
  (match (object-ref doc "lockfileVersion")
    ("yarn-v1"
     (when omit-dev? (error "Yarn v1 lockfiles do not record dev-only dependencies"))
     (for-each (lambda (entry)
                 (let ((url (assoc-ref entry "resolved")))
                   (when (and url (not (string-prefix? "file:" url)))
                     (let ((hash (string-match "#([0-9a-fA-F]{40})$" url)))
                       (proc (if hash (acons "yarnHash" (match:substring hash 1) entry) entry)
                             "resolved" (yarn-archive-url url))))))
               (object-ref doc "entries")))
    (1 (npm (object-ref doc "dependencies") #t))
    ((or 2 3) (npm (object-ref doc "packages") #f))
    ((or "9.0" 9.0)
     (pnpm (object-ref doc "importers")))
    (version (error "unsupported lockfile version" version))))

(define* (install-offline-workspace entries file omit-dev? node helper npm-root
                                    #:key yq resolve? (manager '()) (workspaces '()) (flags '()) (command '()))
  (let* ((lock (or file
                   (match (filter file-exists? '("package-lock.json" "pnpm-lock.yaml" "yarn.lock"))
                     ((path) path)
                     (() (and (not (file-exists? "pnpm-workspace.yaml"))
                              (error "cannot identify the workspace package manager" (getcwd))))
                     (_ (error "specify the workspace lockfile" (getcwd))))))
         (yarn? (and lock (string=? (basename lock) "yarn.lock")))
         (npm? (and lock (string-suffix? ".json" lock)))
         (tool (if (null? manager) (list (cond (yarn? "yarn") (npm? "npm") (else "pnpm"))) manager))
         (cache (or (and npm? (getenv "npm_config_cache"))
                    (mkdtemp (string-append (or (getenv "TMPDIR") "/tmp") "/node-cache-XXXXXX")))))
    (define frozen-lock (and (not resolve?) lock (file-exists? lock) lock))
    (define frozen-pnpm? (and (not (or npm? yarn?)) frozen-lock))
    (define argv
      (if (pair? command) command
          (append tool
                  (if npm?
                      (list (if frozen-lock "ci" "install")
                            "--offline" "--ignore-scripts" "--no-audit" "--no-fund")
                      (list "install" "--offline" "--ignore-scripts"
                            (if frozen-lock "--frozen-lockfile" "--no-frozen-lockfile")))
                  (if omit-dev? (list (if npm? "--omit=dev" "--prod")) '())
                  (append-map (lambda (name)
                                (list (if npm? "--workspace" "--filter") name))
                              workspaces)
                  flags)))
    (when (and yarn? (or resolve? (pair? workspaces)))
      (error "Yarn Classic installation requires a frozen workspace lock"))
    (setenv "npm_config_cache" cache)
    (setenv "XDG_CACHE_HOME" cache)
    (setenv "npm_config_offline" "true")
    (unless (or npm? yarn?)
      (setenv "pnpm_config_pm_on_fail" "ignore")
      ;; The imported Guix inputs fix the candidate releases.
      (setenv "pnpm_config_minimum_release_age" "0")
      (setenv "npm_config_manage_package_manager_versions" "false")
      (call-with-values (lambda () (getrlimit 'nofile))
        (lambda (soft hard) (setrlimit 'nofile hard hard))))
    (let ((pipe (apply open-pipe* OPEN_WRITE node helper npm-root (cond (yarn? "yarn") (npm? "npm") (else "pnpm")) tool)))
      (define documents
        (if (and (not (or npm? yarn?)) lock (file-exists? lock)) (read-node-lock lock yq) '()))
      (define workspace-locks
        (filter (lambda (doc)
                  (or (any (lambda (entry)
                             (any (lambda (key) (assoc key (cdr entry)))
                                  '("dependencies" "devDependencies" "optionalDependencies")))
                           (assoc-ref doc "importers"))
                      (not (assoc-ref (or (assoc-ref (assoc-ref doc "importers") ".") '())
                                      "packageManagerDependencies"))))
                documents))
      (when (and (not resolve?) (> (length workspace-locks) 1))
        (error "ambiguous pnpm workspace lock" lock))
      (scm->json `((entries . ,(list->vector (map list->vector entries)))
                   (lock . ,frozen-lock)
                   (yq . ,yq)
                   (install . ,(and frozen-pnpm? (list->vector argv)))
                   (pnpmLock . ,(and (pair? workspace-locks) (car workspace-locks)))
                   (omitDev . ,omit-dev?)
                   (roots . ,(list->vector
                              (append-map (lambda (doc) (map cdr (assoc-ref doc "importers")))
                                          documents)))) pipe)
      (unless (zero? (close-pipe pipe)) (error "cannot prepare offline package metadata")))
    (when (and resolve? lock (file-exists? lock)) (delete-file lock))
    ;; The helper runs frozen pnpm while the temporary importer declarations
    ;; are in place and restores them before returning.
    (unless frozen-pnpm?
      (apply execlp (car argv) argv))))
