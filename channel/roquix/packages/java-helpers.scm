(define-module (roquix packages java-helpers)
  #:use-module (gnu packages java)
  #:use-module (guix base16)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:export (maven-source java-library-arguments maven-source-arguments))

(define %central "https://repo.maven.apache.org/maven2/")

(define (maven-source group artifact version digest)
  "Fetch the sources classifier of a Maven Central release."
  (origin
    (method url-fetch)
    (uri (string-append %central (string-join (string-split group #\.) "/")
                        "/" artifact "/" version "/" artifact "-" version
                        "-sources.jar"))
    (sha256 (base16-string->bytevector digest))))

(define* (java-library-arguments pkg coordinate
                                 #:key (source-dir "src") (prepare #~#t)
                                 module-name)
  "Ant arguments for a library installed in the Maven repository at COORDINATE."
  (define version (package-version pkg))
  (define runtime (map cadr (package-propagated-inputs pkg)))
  (define artifact (basename (dirname (dirname coordinate))))
  (define group (string-join (string-split (dirname (dirname (dirname coordinate))) #\/) "."))
  (list #:jdk openjdk25
        #:tests? #f
        #:jar-name (basename coordinate)
        #:source-dir source-dir
        #:use-java-modules? #t
        #:build-target "compile"
        #:phases
        #~(modify-phases %standard-phases
            (add-after 'configure 'prepare-sources
              (lambda* (#:key inputs #:allow-other-keys)
                (use-modules (srfi srfi-1))
                ;; Keep Ant itself and source archives off the module path.
                (set-path-environment-variable
                 "CLASSPATH" '("lib/m2" "share/java") (map cdr inputs)
                 #:type 'regular #:pattern "\\.jar$")
                ;; Use javac's debug information and omit Ant's synthetic
                ;; package-info classes for documentation-only packages.
                (substitute* "build.xml"
                  (("<javac ")
                   (string-append "<javac encoding=\"UTF-8\" debug=\"true\" "
                                  "debuglevel=\"source,lines\" createMissingPackageInfoClass=\"false\" ")))
                #$prepare))
            (replace 'install
              (lambda _
                (use-modules (guix build maven pom))
                (define base (string-append #$output "/lib/m2/" #$(string-drop-right coordinate 4)))
                ((generate-pom.xml
                  (string-append base ".pom") #$group #$artifact #$version
                  #:dependencies
                  (map (lambda (input)
                         (let ((pom (get-pom (car (find-files (string-append input "/lib/m2") "\\.pom$")))))
                           (list (pom-groupid pom) (pom-artifactid pom) (pom-version pom))))
                       (list #$@runtime))))
                ;; The JDK jar tool records module packages and fixes timestamps.
                (when #$module-name
                  (call-with-output-file "manifest"
                    (lambda (port) (format port "Automatic-Module-Name: ~a~%" #$module-name))))
                (apply invoke "jar" "--create" "--file" (string-append base ".jar")
                       "--date=1980-01-01T00:00:02Z"
                       (append (if #$module-name '("--manifest" "manifest") '())
                               '("-C" "build/classes" ".")))))
            ;; The dated modular JAR needs neither repacking nor a class-path index.
            (delete 'reorder-jar-content)
            (delete 'generate-jar-indices)
            (delete 'strip-jar-timestamps))))

(define* (maven-source-arguments pkg #:key module-name descriptor prepare)
  "Compile an unpacked Maven source JAR, keeping resources and license files."
  (define uri (origin-uri (package-source pkg)))
  (define coordinate
    (string-append (string-drop-right (string-drop uri (string-length %central))
                                     (string-length "-sources.jar"))
                   ".jar"))
  (define artifact (basename (dirname (dirname coordinate))))
  (java-library-arguments
   pkg coordinate #:module-name module-name
   #:prepare
   #~(begin
       (unless (null? (find-files "src" "\\.(class|jar|so|dll|dylib)$"))
         (error "Unexpected binary in source archive" #$artifact))
       #$(if descriptor #~(copy-file #$descriptor "src/module-info.java") #t)
       #$(or prepare #~#t)
       (with-directory-excursion "src"
         (define source-file?
           (file-name-predicate "(^package\\.html|\\.(java(\\.in)?|DISABLEDjava|puml))$"))
         (define notice?
           (file-name-predicate "(^|-)(LICENSE|NOTICE)(\\..*)?$"))
         (for-each
          (lambda (file)
            (install-file file (string-append "../build/classes/" (dirname file))))
          (find-files "."
            (lambda (file stat)
              (and (not (source-file? file stat))
                   (or (not (string-prefix? "./META-INF/" file))
                       (string-prefix? "./META-INF/services/" file)
                       (notice? file stat))))))))))
