(define-module (roquix packages cryptomator openjfx)
  #:use-module (gnu packages fontutils)
  #:use-module (gnu packages gl)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages gtk)
  #:use-module (gnu packages image)
  #:use-module (gnu packages java)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages xorg)
  #:use-module (guix packages)
  #:use-module (guix modules)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix build-system gnu)
  #:use-module ((guix licenses) #:prefix license:))

(define javafx-modules
  '(("javafx-base")
    ("javafx-graphics" "javafx-base")
    ("javafx-controls" "javafx-graphics")
    ("javafx-fxml" "javafx-controls")))

(define build-modules
  (cons* '(roquix build cryptomator openjfx)
         '(guix build java-utils)
         %default-gnu-modules))

(define shader-libraries
  (list java-antlr4-runtime java-stringtemplate antlr3))

(define-public openjfx-for-cryptomator
  (package
    (name "openjfx-for-cryptomator")
    (version "25.0.2")
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeload.github.com/openjdk/jfx25u/tar.gz/refs/tags/" version "-ga"))
              (file-name (string-append "openjfx-" version ".tar.gz"))
              (sha256 (base32 "02j1vijxf1bghqk8963n0wfbnrs9zqy5if2rj1dvilblcrkxggcs"))))
    (build-system gnu-build-system)
    (arguments
     (list #:tests? #f
           #:modules build-modules
           #:imported-modules
           (source-module-closure build-modules
                                  #:select? (lambda (name) (memq (car name) '(guix roquix))))
           #:make-flags
           #~(list "-f" #$(local-file
                           (canonicalize-path
                            (search-path %load-path "roquix/build/cryptomator/openjfx.mk"))))
           #:phases
           #~(modify-phases %standard-phases
               (replace 'configure
                 (lambda _
                   ;; Decora requests all hardware backends.  Linux only uses ES2.
                   (substitute* (find-files "modules/javafx.graphics/src/jslc" "^JSLC\\.java$")
                     (("OUT_D3D \\| OUT_ES2 \\| OUT_MTL") "OUT_ES2"))
                   (setenv "JAVA_HOME" #$openjdk25:jdk)
                   (set-path-environment-variable
                    "CLASSPATH" '(".") (list #$@shader-libraries)
                    #:type 'regular #:pattern "\\.jar$")))
               (add-before 'build 'compile-javafx
                 (lambda _
                   (compile-javafx #$version '#$(map car javafx-modules))))
               (replace 'install
                 (lambda _
                   ;; Each JAR already includes the native libraries for this system.
                   (for-each
                    (lambda (entry)
                      (let* ((artifact (car entry))
                             (base (string-append artifact "-" #$version))
                             (dir (string-append #$output "/lib/m2/org/openjfx/" artifact "/" #$version)))
                        ((generate-pom.xml
                          (string-append dir "/" base ".pom") "org.openjfx" artifact #$version
                          #:dependencies (map (lambda (dep) (list "org.openjfx" dep #$version))
                                              (cdr entry))))
                        ;; Leave JNI store references visible to Guix.
                        (invoke "jar" "--create" "--no-compress" "--file"
                                (string-append dir "/" base ".jar")
                                "--date=1980-01-01T00:00:02Z" "--module-version" #$version
                                "-C" (string-append "build/modules/javafx." (string-drop artifact 7)) ".")))
                    '#$javafx-modules))))))
    (native-inputs (cons* (list openjdk25 "jdk") pkg-config antlr4
                          shader-libraries))
    (inputs (list gtk+ glib libxtst libx11 libxxf86vm libglvnd pango freetype libjpeg-turbo))
    (home-page "https://openjfx.io/")
    (synopsis "JavaFX desktop modules for Linux")
    (description "OpenJFX provides Java user interface controls, vector graphics,
and FXML loading.")
    (license license:gpl2)))
