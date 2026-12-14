(define-module (roquix packages cryptomator)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages fontutils)
  #:use-module (gnu packages gtk)
  #:use-module ((gnu packages java)
                #:select (java-asm-9.10
                          java-commons-lang3
                          openjdk25))
  #:use-module (gnu packages linux)
  #:use-module (guix build-system maven)
  #:use-module (guix combinators)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (roquix packages java-maven)
  #:use-module (roquix packages java-sources)
  #:use-module (roquix packages java-sources modules)
  #:use-module (roquix packages cryptomator openjfx))

;; The desktop POM and the Linux service providers are the roots.  The
;; libraries' propagated inputs supply the remaining runtime dependencies.

(define desktop-libraries
  (list openjfx-for-cryptomator
        java-cryptofs java-cryptolib java-fuse-nio-adapter java-jfuse-linux-amd64
        java-webdav-nio-adapter java-webdav-nio-adapter-servlet
        java-integrations-api java-integrations-linux java-dbus-java-transport-native-unixsocket
        java-slf4j-api java-logback-core java-logback-classic java-commons-lang3
        java-tiny-oauth2-client java-auth0-jwt java-nimbus-jose-jwt java-jackson-databind
        java-jackson-datatype-jsr310 java-easybind java-zxcvbn java-dagger
        java-jakarta-inject-api java-caffeine))

(define native-libraries
  ;; These libraries are loaded by name at runtime.  Guix tracks the
  ;; other JNI dependencies through the runpaths in the OpenJFX JAR.
  (list gtk+ fontconfig fuse))

(define runtime-libraries
  (fold-tree cons '() (lambda (p) (map cadr (package-propagated-inputs p)))
             desktop-libraries))

;; Guix-generated POMs provide Maven coordinates, while the package
;; definitions carry the license information.

(define (library-licenses package)
  (let ((licenses (package-license package)))
    (if (eq? package openjfx-for-cryptomator)
        '("GPLv2 + Classpath Exception")
        (map license:license-name (if (list? licenses) licenses (list licenses))))))

(define generate-third-party-notices
  #~(lambda _
      (use-modules (guix build maven pom) (ice-9 textual-ports) (srfi srfi-1))
      (define (notices root licenses)
        (filter-map
         (lambda (jar)
           (let* ((pom (get-pom (string-append (string-drop-right jar 4) ".pom")))
                  (group (pom-groupid pom))
                  (artifact (pom-artifactid pom))
                  (version (pom-version pom)))
             ;; Match the upstream exclusion of Cryptomator's own modules.
             (and (not (string=? group "org.cryptomator"))
                  (cons (format #f "~a (~a:~a:~a - https://central.sonatype.com/artifact/~a/~a/~a)"
                                (pom-name pom) group artifact version group artifact version)
                        licenses))))
         (find-files (string-append root "/lib/m2") "\\.jar$")))
      (define entries
        (sort (append-map notices (list #$@runtime-libraries)
                          '#$(map library-licenses runtime-libraries))
              (lambda (a b) (string<? (car a) (car b)))))
      ;; Keep the upstream copyright notice and third-party asset credits.
      (define template
        (call-with-input-file "src/main/resources/license/template.ftl" get-string-all))
      (define header (string-contains template "This program is free software"))
      (define marker "${dependencyMap?size}")
      (define count-marker (string-contains template marker))
      (define body (string-contains template "<#list licenseMap"))
      (define footer (string-contains template "Cryptomator uses other third-party assets"))
      (call-with-output-file "src/main/resources/THIRD-PARTY.txt"
        (lambda (port)
          (display (substring template header count-marker) port)
          (display (length entries) port)
          (display (substring template (+ count-marker (string-length marker)) body) port)
          (for-each
           (lambda (license)
             (format port "    ~a:~%" license)
             (for-each (lambda (entry)
                         (when (member license (cdr entry))
                           (format port "        - ~a~%" (car entry))))
                       entries))
           (sort (delete-duplicates (append-map cdr entries)) string<?))
          (newline port)
          (display (substring template footer) port)))))

(define-public cryptomator
  (package
    (name "cryptomator")
    (version "1.19.2")
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeload.github.com/cryptomator/"
                                  name "/tar.gz/refs/tags/" version))
              (file-name (string-append name "-" version ".tar.gz"))
              (sha256 (base32 "0ir239b13nysfliw3clhiphmi8va2bbxcdmv7s7c0b8mc9zdppmx"))
              (patches
               (list (canonicalize-path
                      (search-path %load-path
                                   "roquix/build/cryptomator/cryptomator-pom.patch"))))))
    (build-system maven-build-system)
    (supported-systems '("x86_64-linux"))
    (native-inputs (list java-dagger-compiler java-annotations java-asm-9.10))
    (inputs (cons bash-minimal (append native-libraries desktop-libraries)))
    (arguments
     (list
      #:jdk openjdk25
      #:tests? #f
      #:exclude
      '(("org.apache.maven.plugins" . ("maven-dependency-plugin"
                                      "maven-surefire-plugin"))
         ("org.codehaus.mojo" . ("license-maven-plugin")))
      #:phases
      #~(modify-phases %standard-phases
          (add-before 'configure 'configure-desktop
            (lambda _
              ;; Guix Maven uses Guice with CGLIB on the Java 25 VM.
              (setenv "MAVEN_OPTS" "--add-opens=java.base/java.lang=ALL-UNNAMED")
              ;; Guix's Commons Lang JAR derives its module name from its filename.
              (substitute* "src/main/java/module-info.java"
                (("requires org\\.apache\\.commons\\.lang3;") "requires commons.lang3;"))
              (setenv "MAVEN_ARGS"
                      (string-append
                       "-Plinux -Dmaven.test.skip=true"
                       " -Dproject.build.outputTimestamp=1980-01-01T00:00:02Z"
                       " -Ddagger.compiler.version="
                       #$(package-version java-dagger-compiler)
                       " -Dasm.version=" #$(package-version java-asm-9.10)))))
          (add-before 'build 'generate-third-party-notices #$generate-third-party-notices)
          (replace 'install
            (lambda _
              (let* ((share (string-append #$output "/share"))
                     (mods (string-append share "/cryptomator/mods"))
                     (bin (string-append #$output "/bin/cryptomator")))
                (define (link-jar jar)
                  (symlink jar (string-append mods "/" (basename jar))))
                ;; The Guix Commons Lang package installs its license separately
                ;; and omits NOTICE.txt from the JAR.
                (let ((doc (string-append share "/doc/cryptomator-"
                                          #$version "/commons-lang3")))
                  (mkdir-p doc)
                  (invoke "tar" "xf" #$(package-source java-commons-lang3)
                          "-C" doc "--strip-components=1" "--wildcards" "*/NOTICE.txt"))
                (mkdir-p mods)
                (install-file (string-append "target/cryptomator-" #$version ".jar") mods)
                (for-each link-jar
                          (search-path-as-list '("lib/m2") (list #$@runtime-libraries)
                                               #:type 'regular #:pattern "\\.jar$"))
                (mkdir-p (dirname bin))
                (call-with-output-file bin
                  (lambda (port)
                    (format port "#!~a/bin/sh
export LD_LIBRARY_PATH=~a${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
config=\"$HOME/.config/Cryptomator\"
data=\"$HOME/.local/share/Cryptomator\"
exec ~a/bin/java \\
  --enable-native-access=~a \\
  -Dcryptomator.appVersion=~a \\
  -Dcryptomator.settingsPath=\"$config/settings.json\" \\
  -Dcryptomator.ipcSocketPath=\"$config/ipc.socket\" \\
  -Dcryptomator.logDir=\"$data/logs\" \\
  -Dcryptomator.mountPointsDir=\"$data/mnt\" \\
  -Dcryptomator.pluginDir=\"$data/plugins\" \\
  -Dcryptomator.p12Path=\"$config/key.p12\" \\
  -p '~a' -m org.cryptomator.desktop/org.cryptomator.launcher.Cryptomator \"$@\"~%"
                            #$bash-minimal
                            (string-join
                             (search-path-as-list '("lib") (list #$@native-libraries))
                             ":")
                            #$openjdk25:jdk
                            (string-join '("javafx.graphics"
                                           "org.cryptomator.jfuse.linux.amd64"
                                           "org.purejava.appindicator") ",")
                            #$version mods)))
                (chmod bin #o555)
                (for-each (lambda (file)
                            (install-file file (string-append share "/mime/packages")))
                          (find-files "dist/linux/common" "^application-.*\\.xml$"))
                (for-each (lambda (file dir)
                            (install-file
                             (string-append "dist/linux/common/"
                                            "org.cryptomator.Cryptomator." file)
                             (string-append share "/" dir)))
                          '("desktop" "svg" "metainfo.xml")
                          '("applications" "icons/hicolor/scalable/apps" "metainfo")))))
          (add-after 'install 'check-module
            (lambda _
              (invoke (string-append #$output "/bin/cryptomator") "--version"))))))
    (home-page "https://cryptomator.org/")
    (synopsis "Encrypt files for cloud storage")
    (description "Cryptomator provides a desktop interface to create and mount
encrypted vaults whose contents can be synchronized through cloud storage.")
    (license license:gpl3+)))
