(define-module (roquix build cryptomator openjfx)
  #:use-module (guix build utils)
  #:export (compile-javafx))

(define graphics "modules/javafx.graphics/src")
(define shaders "build/shaders")
(define modules "build/modules")
(define headers "build/include")

(define (source-files dir pattern)
  (find-files dir pattern #:enter? (lambda (path . _) (string=? path dir))))

(define (generate-shaders)
  (define compiler "build/shaders/compiler")
  (define flags
    (append (list "--module-path" modules "--add-modules" "javafx.graphics")
            (map (lambda (suffix)
                   (string-append "--add-exports=javafx.graphics/com.sun.scenario.effect"
                                  suffix "=ALL-UNNAMED"))
                 '("" ".light" ".impl.state"))))
  (mkdir-p compiler)
  (invoke "antlr4" "-o" "build/shaders/parser" "-package" "com.sun.scenario.effect.compiler"
          "-visitor" (canonicalize-path (car (find-files graphics "^JSL\\.g4$"))))
  (apply invoke "javac" "-d" compiler
         (append (find-files "build/shaders/parser" "\\.java$")
                 (find-files (string-append graphics "/jslc/java") "\\.java$")))
  (for-each
   (lambda (kind)
     (let* ((src (string-append graphics "/main/jsl-" kind))
            (tools (string-append shaders "/" kind))
            (dest (string-append shaders "/jsl-" kind))
            (cp (string-join (list compiler (string-append graphics "/jslc/resources")
                                   tools src (getenv "CLASSPATH")) ":"))
            (args (list "-i" src "-o" dest "-t" "-pkg")))
       (mkdir-p tools)
       (apply invoke "javac" (append flags (list "-cp" cp "-d" tools)
                                     (source-files src "\\.java$")))
       (if (string=? kind "decora")
           (apply invoke "java"
                  (append flags (list "-cp" cp "GenAllDecoraShaders") args
                          '("com/sun/scenario/effect" "-all" "GenAllDecoraShaders")))
           (for-each
            (lambda (file)
              (apply invoke "java" "-cp" cp "CompileJSL"
                     (append args (list "com/sun/prism" "-es2" "-name" file))))
            (source-files src "\\.jsl$")))
       (for-each
        (lambda (file)
          (install-file file (string-append modules "/javafx.graphics"
                                            (string-drop (dirname file) (string-length dest)))))
        (find-files dest "\\.frag$"))))
   '("decora" "prism")))

(define (compile-javafx version artifacts)
  (mkdir-p headers)
  (copy-file "modules/javafx.base/src/main/version-info/VersionInfo.java"
             "build/VersionInfo.java")
  (substitute* "build/VersionInfo.java"
    (("@RELEASE_VERSION_SHORT@") version)
    (("@RELEASE_VERSION_LONG@") (string-append version "+4"))
    (("@(BUILD_TIMESTAMP|HUDSON_JOB_NAME|HUDSON_BUILD_NUMBER|RELEASE_SUFFIX)@") ""))
  (for-each
   (lambda (artifact)
     (let* ((module (string-map (lambda (c) (if (char=? c #\-) #\. c)) artifact))
            (src (string-append "modules/" module "/src/main"))
            (resources (string-append src "/resources"))
            (classes (string-append modules "/" module))
            (args (list "-encoding" "UTF-8" "-h" headers "--module-path" modules "-d" classes)))
       (mkdir-p classes)
       (apply invoke "javac"
              (append args (find-files (string-append src "/java") "\\.java$")
                      (if (string=? module "javafx.base") '("build/VersionInfo.java") '())))
       (when (file-exists? resources)
         (copy-recursively resources classes))
       (when (string=? module "javafx.graphics")
         (generate-shaders)
         (apply invoke "javac"
                (append args (find-files "build/shaders/jsl-decora" "\\.java$")
                        (find-files "build/shaders/jsl-prism" "\\.java$"))))))
   artifacts))
