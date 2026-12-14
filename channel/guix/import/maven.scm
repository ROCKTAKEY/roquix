;;; This file is part of roquix.  See LICENSE for licensing terms.

(define-module (guix import maven)
  #:use-module (gcrypt hash)
  #:use-module (guix base16)
  #:use-module (guix build maven pom)
  #:use-module (guix build utils)
  #:use-module (guix http-client)
  #:use-module (guix packages)
  #:use-module ((guix ui) #:select (fill-paragraph))
  #:use-module ((guix import utils) #:select (spdx-string->license))
  #:use-module (ice-9 match)
  #:use-module (ice-9 regex)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-11)
  #:export (maven->guix-packages))

(define (fail message . args)
  (throw 'maven-error (apply format #f message args)))

(define (coordinate text)
  (match (string-split text #\:)
    ((group artifact version)
     (unless (and (every (lambda (part)
                           (string-match "^[A-Za-z0-9_][A-Za-z0-9_.+-]*$" part))
                         (append (string-split group #\.) (list artifact version)))
                  (not (member version '("LATEST" "RELEASE")))
                  (not (string-suffix? "-SNAPSHOT" version)))
       (fail "expected a fixed Maven release, got ~s" text))
     (list group artifact version))
    (_ (fail "expected group:artifact:version, got ~s" text))))

(define (artifact-path gav)
  (match gav
    ((group artifact version)
     (string-append (group->dir group) "/" artifact "/" version "/"
                    artifact "-" version))))

(define (read-pom port)
  (call-with-temporary-output-file
   (lambda (file out)
     (dump-port port out)
     (force-output out)
     (get-pom file))))

(define (field node key)
  (match (pom-ref node key)
    (((? string? value) . _) (string-trim-both value))
    (_ #f)))

(define (children node key)
  (filter-map (lambda (x) (and (pair? x) (pom-ref (list x) key))) node))

(define (properties pom)
  (filter-map
   (match-lambda
     (((? symbol? name) (? string? value))
      (cons (last (string-split (symbol->string name) #\:))
            (string-trim-both value)))
     (_ #f))
   (or (pom-ref pom "properties") '())))

(define (expand value bindings)
  (let loop ((text value) (seen '()))
    (let ((m (and text (string-match "[$][{]([^}]+)[}]" text))))
      (if m
          (let* ((key (match:substring m 1))
                 (replacement (assoc-ref bindings key)))
            (unless (and replacement (< (length seen) 64)
                         (not (member text seen)))
              (fail "unresolved or cyclic Maven property in ~s" value))
            (loop (string-append (match:prefix m) replacement (match:suffix m))
                  (cons text seen)))
          text))))

(define (license-expression names)
  (define (lookup name)
    (or (spdx-string->license name)
        (assoc-ref '(("The Apache Software License, Version 2.0" . license:asl2.0)
                     ("Apache License, Version 2.0" . license:asl2.0)
                     ("The Apache License, Version 2.0" . license:asl2.0)
                     ("Apache License 2.0" . license:asl2.0)
                     ("Apache 2.0" . license:asl2.0)
                     ("Apache Software License - Version 2.0" . license:asl2.0)
                     ("Eclipse Public License - Version 1.0" . license:epl1.0)
                     ("Eclipse Public License - Version 2.0" . license:epl2.0)
                     ("EPL 2.0" . license:epl2.0)
                     ("GNU Lesser General Public License (LGPLV3+)" . license:lgpl3+)
                     ("The MIT License (MIT)" . license:expat)
                     ("The MIT License" . license:expat)
                     ("MIT License" . license:expat)
                     ("The BSD 2-Clause License" . license:bsd-2)
                     ("GNU Affero General Public License (AGPL) version 3.0"
                      . license:agpl3))
                   name)))
  (let ((licenses (map lookup names)))
    (cond ((or (null? licenses) (not (every symbol? licenses))) #f)
          ((null? (cdr licenses)) (car licenses))
          (else (cons 'list licenses)))))

(define (java-name gav)
  (string->symbol
   (string-append "java-"
                  (string-map (lambda (c) (if (memv c '(#\. #\_)) #\- c))
                              (string-downcase (cadr gav))))))

(define (existing-java-package gav)
  ;; A name and version alone cannot distinguish different Maven groups.
  (let* ((name (java-name gav))
         (var (module-variable (resolve-interface '(gnu packages java)) name))
         (pkg (and var (variable-ref var)))
         (src (and (package? pkg) (package-source pkg)))
         (uri (and (origin? src) (origin-uri src))))
    (and (string? uri)
         (string=? (package-version pkg) (last gav))
         (string-suffix? (string-append "/" (artifact-path gav) "-sources.jar") uri)
         `(@ (gnu packages java) ,name))))

(define (maven-package-expression gav name digest license inputs propagated-inputs
                                  node env module-name)
  "Return a plain Guix definition.  Only the importing process reads POMs."
  (define (metadata key)
    ;; A profile-specific property in descriptive text need not block a build.
    (catch 'maven-error
      (lambda ()
        (let ((words (string-tokenize (expand (or (field node key) "") env))))
          (and (pair? words) (string-join words))))
      (lambda (_ message)
        (format (current-error-port) "~a: ~a~%" name message)
        #f)))
  (define (description text)
    (fill-paragraph
     (if (memv (string-ref text (- (string-length text) 1)) '(#\. #\! #\?))
         text
         (string-append text "."))
     78 18))
  (match gav
    ((group artifact version)
     `(define-public ,name
        (package
          (name ,(symbol->string name))
          (version ,version)
          (source (maven-source ,group ,artifact version ,digest))
          (build-system ant-build-system)
          (arguments
           (maven-source-arguments this-package
                                   ,@(if module-name
                                         `(#:module-name ,module-name)
                                         '())))
          ,@(if (null? inputs) '() `((inputs (list ,@inputs))))
          ,@(if (null? propagated-inputs) '()
                `((propagated-inputs (list ,@propagated-inputs))))
          (home-page ,(or (metadata "url")
                          (string-append "https://central.sonatype.com/artifact/"
                                         group "/" artifact)))
          (synopsis ,(or (metadata "name") (string-append "Java library " artifact)))
          (description ,(or (and=> (metadata "description") description)
                            (string-append "This package provides " artifact
                                           " for Java applications.")))
          (license ,license))))))

(define* (maven->guix-packages text #:key recursive? repository module-name name
                               (provided '()))
  "Return dependency-first definitions for the release TEXT.  REPOSITORY
may be a local mirror of Maven Central.  MODULE-NAME supplies the root JAR's
Automatic-Module-Name when it is missing from the source archive.  NAME is
an optional Guix binding for the requested package.  PROVIDED lists
group:artifact pairs needed only at compile time, including optional dependencies."
  (define root (coordinate text))
  (define cache (make-hash-table))
  (define selected (make-hash-table))
  (define result '())
  (define (read-artifact gav suffix reader)
    (let ((path (string-append (artifact-path gav) suffix)))
      (catch #t
        (lambda ()
          (let ((port (if repository
                          (open-file (string-append repository "/" path) "rb")
                          (http-fetch (string-append "https://repo.maven.apache.org/maven2/"
                                                     path)))))
            (dynamic-wind (const #t) (lambda () (reader port))
                          (lambda () (close-port port)))))
        (lambda (key . args)
          (fail "cannot read ~a (~a)" path key)))))
  (define (pom gav)
    (or (hash-ref cache gav)
        (let ((node (read-artifact gav ".pom" read-pom)))
          (hash-set! cache gav node)
          node)))
  (define (parents gav seen)
    (when (member gav seen) (fail "cyclic Maven parent ~s" gav))
    (let* ((node (pom gav)) (parent (pom-ref node "parent")))
      (cons node
            (if parent
                (parents (dependency-coordinate parent (properties node))
                         (cons gav seen))
                '()))))
  (define (checked-coordinate ga version)
    (unless (every string? (cons version ga))
      (fail "missing Maven dependency coordinates or version for ~s" ga))
    (coordinate (string-join (append ga (list version)) ":")))
  (define (dependency-coordinate dep env)
    (define (get key) (expand (field dep key) env))
    (checked-coordinate (list (get "groupId") (get "artifactId")) (get "version")))
  (define (environment gav chain)
    (match gav
      ((group artifact version)
       (append `(("project.name" . ,(field (car chain) "name"))
                 ("project.version" . ,version) ("pom.version" . ,version)
                 ("version" . ,version) ("project.groupId" . ,group)
                 ("project.artifactId" . ,artifact))
               (append-map properties chain)))))
  (define (management gav chain env seen)
    (when (member gav seen) (fail "cyclic Maven BOM ~s" gav))
    (append-map
     (lambda (node)
       (let ((deps (children (or (pom-ref (or (pom-ref node "dependencyManagement")
                                             '()) "dependencies") '())
                             "dependency")))
         (append-map
          (lambda (d)
            (if (equal? "import" (field d "scope"))
                (let* ((id (dependency-coordinate d env))
                       (chain (parents id '())))
                  (management id chain (environment id chain) (cons gav seen)))
                (list (cons (map (lambda (k) (expand (field d k) env))
                                 '("groupId" "artifactId"))
                            (lambda (key) (expand (field d key) env))))))
          (stable-sort deps (lambda (a b)
                              (and (not (equal? "import" (field a "scope")))
                                   (equal? "import" (field b "scope"))))))))
     chain))
  ;; Imported BOMs resolve properties in their own environment.
  (define root-management
    (delay
      (let ((chain (parents root '())))
        (management root chain (environment root chain) '()))))
  (define models (make-hash-table))
  (define groups (make-hash-table))
  (define (base-name gav)
    (if (and name (equal? root gav)) name (java-name gav)))
  (define (binding gav)
    (let ((name (base-name gav)))
      (if (> (length (hash-ref groups name)) 1)
          (string->symbol
           (string-append (symbol->string name) "-"
                          (last (string-split (car gav) #\.))))
          name)))
  (define (dependencies gav chain env)
    (define direct? (equal? gav root))
    (define managed
      (if direct? root-management (delay (management gav chain env '()))))
    (define seen '())
    (define (dependency dep)
      (define (get key) (expand (field dep key) env))
      (define ga (list (get "groupId") (get "artifactId")))
      ;; Direct declarations override their defaults.  On transitive edges
      ;; the root's management takes precedence before version mediation.
      (define (effective key)
        (define (lookup table)
          (and=> (assoc-ref (force table) ga) (lambda (ref) (ref key))))
        (or (and (not direct?) (lookup root-management))
            (get key)
            (lookup managed)))
      (define scope (or (effective "scope") "compile"))
      (define compile-only?
        (and direct? (pair? provided)
             (member (string-join ga ":") provided)))
      ;; Child declarations override those inherited from a parent.
      (and (not (member ga seen))
           (begin (set! seen (cons ga seen)) #t)
           (not (equal? scope "test"))
           (or compile-only? (not (equal? (get "optional") "true")))
           (let ((id (checked-coordinate ga (effective "version"))))
             (cond
              ((equal? id gav)
               (format (current-error-port) "~a: review self dependency ~s~%"
                       (java-name gav) id)
               #f)
              ;; This empty artifact only prevents duplicate Guava classes.
              ((equal? id '("com.google.guava" "listenablefuture"
                            "9999.0-empty-to-avoid-conflict-with-guava")) #f)
              ((or (not (member scope '("compile" "runtime" "provided")))
                   (not (equal? (or (get "type") "jar") "jar"))
                   (field dep "classifier"))
               (fail "unsupported dependency in ~a: ~s" (java-name gav) id))
              (else (cons (if compile-only? "provided" scope) id))))))
    (append-map (lambda (p)
                  (filter-map dependency
                              (children (or (pom-ref p "dependencies") '())
                                        "dependency")))
                chain))
  (define (load-model gav)
    (let* ((chain (parents gav '()))
           (node (car chain))
           (env (environment gav chain))
           (deps (dependencies gav chain env))
           (licenses (or (any (lambda (p) (pom-ref p "licenses")) chain) '()))
           (names (filter-map (lambda (n) (field n "name"))
                              (children licenses "license")))
           (license (license-expression names)))
      (define (emit resolve)
        (define digest
          (read-artifact gav "-sources.jar"
                         (lambda (port)
                           (bytevector->base16-string (port-sha256 port)))))
        (define (bindings deps)
          (map (lambda (dep) (resolve (cdr dep))) deps))
        (let-values (((inputs runtime)
                      (partition (lambda (dep) (equal? (car dep) "provided")) deps)))
          (maven-package-expression
           gav (binding gav) digest license (bindings inputs) (bindings runtime)
           node env (and (equal? gav root) module-name))))
      (unless license
        (format (current-error-port) "~a: review license ~s~%" (java-name gav) names))
      (hash-set! models (take gav 2) emit)
      (map cdr deps)))
  ;; Select the nearest version first, preserving declaration order on ties.
  (define (select gav)
    (let* ((ga (take gav 2))
           (name (base-name gav))
           (previous (hash-ref selected ga)))
      (if previous
          (begin
            (unless (equal? previous gav)
              (format (current-error-port) "~a: selected ~a over ~a~%"
                      name (last previous) (last gav)))
            #f)
          (begin
            (hash-set! selected ga gav)
            (hash-set! groups name (cons ga (hash-ref groups name '())))
            gav))))
  (define (visit gav stack)
    (define (resolve id)
      (let ((chosen (hash-ref selected (take id 2))))
        (or (existing-java-package chosen) (visit chosen (cons gav stack)))))
    (when (member gav stack) (fail "cyclic Maven dependency ~s" gav))
    (let* ((ga (take gav 2))
           (model (hash-ref models ga)))
      (when model
        (let ((expr (model resolve)))
          (hash-remove! models ga)
          (set! result (cons expr result))))
      (binding gav)))
  (let loop ((level (list (select root))))
    (unless (null? level)
      (let* ((deps (append-map load-model level))
             (next (filter-map select deps)))
        (when recursive?
          (loop (remove existing-java-package next))))))
  (let ((names (map binding (hash-map->list (lambda (_ id) id) selected))))
    (unless (= (length names) (length (delete-duplicates names)))
      (fail "ambiguous Java package names: ~s" names)))
  (visit root '())
  (reverse result))
