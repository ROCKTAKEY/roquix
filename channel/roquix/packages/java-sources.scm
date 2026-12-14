;;; Libraries with reviewed inputs, source changes or custom build steps.
;;; Keep definitions reproduced by the Maven importer in java-maven.scm.
(define-module (roquix packages java-sources)
  #:use-module ((gnu packages java)
                #:select (java-bouncycastle-1.77
                          java-commons-compiler
                          java-error-prone-annotations
                          java-httpcomponents-httpclient
                          java-jakarta-activation-api
                          java-janino
                          java-jansi
                          java-jsr250
                          java-jsr305
                          java-osgi-annotation))
  #:use-module (gnu packages java-compression)
  #:use-module (guix build-system ant)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (roquix packages java-helpers)
  #:use-module (roquix packages java-sources modules)
  #:use-module (roquix packages java-maven))

(define-public java-checker-compat-qual
  (package
    (name "java-checker-compat-qual")
    (version "2.5.3")
    (source
     (maven-source "org.checkerframework" "checker-compat-qual" version
                   "68011773fd60cfc7772508134086787210ba2a1443e3f9c3f5d4233a226c3346"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package))
    (home-page "https://checkerframework.org")
    (synopsis "Checker Qual")
    (description "Checker Qual is the set of annotations (qualifiers) and supporting classes
used by the Checker Framework to type check Java source code. Please see
artifact: org.checkerframework:checker.")
    (license (list license:gpl2 license:expat))))

(define-public java-jakarta-servlet-api
  (package
    (name "java-jakarta-servlet-api")
    (version "5.0.0")
    (source
     (maven-source "jakarta.servlet" "jakarta.servlet-api" version
                   "2f076d78e4b70a48bb344418cae2f00d732e477a981a396d10fa1300e19465d5"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:module-name "jakarta.servlet"))
    (home-page "https://projects.eclipse.org/projects/ee4j.servlet")
    (synopsis "Jakarta Servlet")
    (description "This package defines the Jakarta Servlet API for Java web applications.")
    (license (list license:epl2.0 license:gpl2))))

(define-public java-jakarta-mail-api
  (package
    (name "java-jakarta-mail-api")
    (version "2.1.5")
    (source
     (maven-source "jakarta.mail" "jakarta.mail-api" version
                   "1deda3bda890b39c96f8c6af3d144fb71d45a103db749091bc725679336c4107"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package))
    (inputs (list java-jakarta-activation-api))
    (home-page "https://central.sonatype.com/artifact/jakarta.mail/jakarta.mail-api")
    (synopsis "Jakarta Mail API")
    (description "This package provides the Jakarta Mail API for sending and receiving mail.")
    (license (list license:epl2.0 license:gpl2))))

(define-public java-auto-common
  (package
    (name "java-auto-common")
    (version "0.10")
    (source
     (maven-source "com.google.auto" "auto-common" version
                   "e227d5aa864a9d59d8196540ee90995204f3458201138a638df9b0af609aef17"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package))
    (propagated-inputs (list java-guava java-javapoet))
    (home-page "https://central.sonatype.com/artifact/com.google.auto/auto-common")
    (synopsis "Auto Common Libraries")
    (description "Common utilities for creating annotation processors.")
    (license license:asl2.0)))

(define-public java-dagger-producers
  (package
    (name "java-dagger-producers")
    (version "2.24")
    (source
     (maven-source "com.google.dagger" "dagger-producers" version
                   "c71be2300f3a489da4d4cd9bbbbe05fb38ad6b25559c7d374de57581fec407ac"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package))
    (inputs (list java-error-prone-annotations java-j2objc-annotations))
    (propagated-inputs (list java-dagger-2.24 java-guava java-checker-compat-qual))
    (home-page "https://github.com/google/dagger")
    (synopsis "Dagger Producers")
    (description "A fast dependency injector for Android and Java.")
    (license license:asl2.0)))

(define %tink-sources
  (list
   (maven-source "com.google.crypto.tink" "tink" "1.16.0"
                        "44672360227d35acb46bcf8a5e52fd6d51b4fabe4ff40858091a656839731618")
   (maven-source "com.google.protobuf" "protobuf-java" "4.28.2"
                        "b339bcc1b424b708d40c11d39fda85f00f9c4b80b0055b3b2c4dbc719f670c07")))

(define (prepare-nimbus)
  #~(begin
      ;; Use the shared modules in place of Nimbus's bundled copies.
      (delete-file-recursively "src/com/nimbusds/jose/shaded")
      (substitute* "src/module-info.java"
        (("requires static (jcip\\.annotations|com\\.google\\.gson);" _ module)
         (string-append "requires " module ";")))
      ;; Tink and Bouncy Castle are optional compile-time APIs.
      (mkdir-p "provided")
      (with-directory-excursion "provided"
        (for-each (lambda (source) (invoke "jar" "xf" source))
                  (list #$@%tink-sources)))
      (for-each delete-file (find-files "provided" "^module-info.java$"))
      (apply invoke "javac" "-proc:none" "-sourcepath" "provided" "-d" "tink-classes"
             "provided/com/google/crypto/tink/config/internal/TinkFipsDisabled.java"
             (map (lambda (name) (string-append "provided/com/google/crypto/tink/subtle/" name ".java"))
                  '("Ed25519Sign" "Ed25519Verify" "X25519" "XChaCha20Poly1305")))
      (invoke "jar" "cf" "com.google.crypto.tink.jar" "-C" "tink-classes" ".")
      (setenv "CLASSPATH"
              (string-join (cons* (getenv "CLASSPATH") "com.google.crypto.tink.jar"
                                  (find-files #$java-bouncycastle-1.77 "\\.jar$")) ":"))))

(define (prepare-auto-value-annotations)
  ;; The archive also contains the annotation processor implementation.
  #~(for-each delete-file
              (remove (lambda (file)
                        (member file '("src/com/google/auto/value/AutoValue.java"
                                       "src/com/google/auto/value/extension/memoized/Memoized.java")))
                      (find-files "src"))))

(define (prepare-logback-core)
  #~(begin
      (symlink (car (find-files #$java-jansi "\\.jar$")) "org.fusesource.jansi.jar")
      (setenv "CLASSPATH" (string-append (getenv "CLASSPATH") ":org.fusesource.jansi.jar"))))

(define (prepare-httpcore version)
  #~(substitute* "src/org/apache/http/version.properties"
      (("[$][{]pom.version[}]") #$version)
      (("[$][{]mvn.timestamp[}]") "1980-01-01")))

(define-public java-httpcore
  (package
    (name "java-httpcore")
    (version "4.4.16")
    (source
     (maven-source "org.apache.httpcomponents" "httpcore" version
                   "705f8cf3671093b6c1db16bbf6971a7ef400e3819784f1af53e5bc3e67b5a9a0"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:module-name "org.apache.httpcomponents.httpcore"
                             #:prepare (prepare-httpcore version)))
    (home-page "http://hc.apache.org/httpcomponents-core-ga")
    (synopsis "Apache HttpCore")
    (description "Apache HttpComponents Core (blocking I/O).")
    (license license:asl2.0)))

(define-public java-logback-core
  (package
    (name "java-logback-core")
    (version "1.5.32")
    (source
     (maven-source "ch.qos.logback" "logback-core" version
                   "a73a40370a2a086a36b626b71f16c529e54e2a75845faf08134b689c607508e1"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:prepare (prepare-logback-core)))
    (inputs (list java-jakarta-mail-api java-jakarta-servlet-api java-xz
                  java-commons-compiler java-janino java-jakarta-activation-api))
    (home-page "https://central.sonatype.com/artifact/ch.qos.logback/logback-core")
    (synopsis "Logback Core Module")
    (description "logback-core module.")
    (license (list license:epl2.0 license:lgpl2.1))))

(define-public java-nimbus-jose-jwt
  (package
    (name "java-nimbus-jose-jwt")
    (version "10.5")
    (source
     (maven-source "com.nimbusds" "nimbus-jose-jwt" version
                   "8bbeaf8777a56f1f0efc70df60fcd6d416bfa4977aba3d00620b004af1f9d116"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:descriptor
                             (module-descriptor
                              "https://bitbucket.org/connect2id/nimbus-jose-jwt/raw/10.5/src/main/java9/module-info.java"
                              "fe1493af112fc1c9daa47a052c38a751a487905929eb8e35dfc93b48992ca807")
                             #:prepare (prepare-nimbus)))
    (inputs (list java-error-prone-annotations java-jsr305))
    (propagated-inputs (list java-gson java-jcip-annotations))
    (home-page "https://bitbucket.org/connect2id/nimbus-jose-jwt")
    (synopsis "Nimbus JOSE+JWT")
    (description "Java library for Javascript Object Signing and Encryption (JOSE) and JSON
Web Tokens (JWT).")
    (license license:asl2.0)))

(define-public java-auto-value-annotations-for-dagger
  (package
    (name "java-auto-value-annotations-for-dagger")
    (version "1.11.0")
    (source
     (maven-source "com.google.auto.value" "auto-value-annotations" version
                   "d7941e5f19bb38afcfa85350d57e5245856c23c98c2bbe32f6d31b5577f2bc33"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:prepare (prepare-auto-value-annotations)))
    (home-page "https://github.com/google/auto/tree/main/value")
    (synopsis "AutoValue Annotations")
    (description "Immutable value-type code generation for Java 8+.")
    (license license:asl2.0)))

(define-public java-jackrabbit-webdav
  (package
    (name "java-jackrabbit-webdav")
    (version "2.22.3")
    (source
     (maven-source "org.apache.jackrabbit" "jackrabbit-webdav" version
                   "13c149b89c4c4298008de71259c78c90d7cf438e10500499578cf3a2f0250d46"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package))
    ;; Propagating HttpClient and jcl-over-slf4j introduces a second SLF4J
    ;; module.  Use the servlet API already provided by Jetty.
    (inputs (list java-httpcomponents-httpclient java-osgi-annotation))
    (propagated-inputs (list java-httpcore java-jetty-servlet-api java-slf4j-api))
    (home-page "https://central.sonatype.com/artifact/org.apache.jackrabbit/jackrabbit-webdav")
    (synopsis "Jackrabbit WebDAV Library")
    (description "Generic WebDAV Library.")
    (license license:asl2.0)))

(define-public java-logback-classic
  (package
    (name "java-logback-classic")
    (version "1.5.32")
    (source
     (maven-source "ch.qos.logback" "logback-classic" version
                   "be553204e18ce1f628c535bb063a1e611182854d15154382b00afd4968ce591f"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package))
    (inputs (list java-jakarta-mail-api java-jakarta-servlet-api
                  java-jakarta-activation-api))
    (propagated-inputs (list java-logback-core java-slf4j-api))
    (home-page "https://central.sonatype.com/artifact/ch.qos.logback/logback-classic")
    (synopsis "Logback Classic Module")
    (description "logback-classic module.")
    (license (list license:epl2.0 license:lgpl2.1))))

(define-public java-dagger-spi
  (package
    (name "java-dagger-spi")
    (version "2.24")
    (source
     (maven-source "com.google.dagger" "dagger-spi" version
                   "bd9e48ac8c5bab3fd9c2241e78fb2be243e8388c8b3487e8f0cfc984949dd21a"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package))
    (inputs (list java-error-prone-annotations))
    (propagated-inputs (list java-jsr250 java-dagger-producers java-auto-common
                             java-auto-value-annotations-for-dagger java-javapoet))
    (home-page "https://github.com/google/dagger")
    (synopsis "Dagger SPI")
    (description "A fast dependency injector for Android and Java.")
    (license license:asl2.0)))

(define binding-graph-proxies
  ;; This companion to the SPI is in the upstream tag and omitted from its sources classifier.
  (origin
    (method url-fetch)
    (uri "https://raw.githubusercontent.com/google/dagger/dagger-2.24/java/dagger/model/BindingGraphProxies.java")
    (sha256 (base32 "0sn1pggrjyqj29linskm5yc68yfy4xvwkskyivlp8c502in3rn3f"))))

(define (prepare-dagger-compiler)
  #~(begin
      (with-directory-excursion "src"
        (delete-file-recursively "dagger/errorprone")
        (invoke "patch" "-p1" "-i" #$(local-file
                                (canonicalize-path
                                 (search-path %load-path
                                              "roquix/build/java/dagger-jdk25.patch"))))
        (copy-file #$binding-graph-proxies "BindingGraphProxies.java"))
      (mkdir-p "build/classes/META-INF/services")
      (call-with-output-file "build/classes/META-INF/services/javax.annotation.processing.Processor"
        (lambda (port) (display "dagger.internal.codegen.ComponentProcessor\n" port)))))

(define-public java-dagger-compiler
  (package
    (name "java-dagger-compiler")
    (version "2.24")
    (source
     (maven-source "com.google.dagger" "dagger-compiler" version
                   "0c6f15ef2f0171bcda4a2b8a7d7078f4108dc3f097c9a5d4f46cd84adb7b7e23"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:prepare (prepare-dagger-compiler)))
    (inputs (list java-error-prone-annotations java-j2objc-annotations))
    (propagated-inputs (list java-dagger-spi))
    (home-page "https://github.com/google/dagger")
    (synopsis "Dagger Compiler")
    (description "A fast dependency injector for Android and Java.")
    (license license:asl2.0)))

(define-public java-webdav-nio-adapter-servlet
  (package
    (name "java-webdav-nio-adapter-servlet")
    (version "1.2.12")
    (source
     (maven-source "org.cryptomator" "webdav-nio-adapter-servlet" version
                   "ef88de81f082a2bce98d16aa9766d9701bc147f2d1703bb5ac4c1bb3810762e5"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:module-name "org.cryptomator.frontend.webdav.servlet"))
    (propagated-inputs (list java-guava java-jackrabbit-webdav java-jetty-servlet-api
                             java-slf4j-api))
    (home-page "https://github.com/cryptomator/webdav-nio-adapter-servlet")
    (synopsis "WebDAV-NIO Adapter Servlet")
    (description "Servlet serving NIO directory contents as WebDAV resources.")
    (license license:agpl3)))

(define-public java-webdav-nio-adapter
  (package
    (name "java-webdav-nio-adapter")
    (version "3.0.1")
    (source
     (maven-source "org.cryptomator" "webdav-nio-adapter" version
                   "dcc2806d51730482e32cb93547d8b2ad67b15ee13cf0b88b0ec7280a5a1527f5"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package))
    (inputs (list java-annotations))
    (propagated-inputs (list java-webdav-nio-adapter-servlet java-integrations-api
                             java-jetty-server java-jetty-servlet java-slf4j-api))
    (home-page "https://github.com/cryptomator/webdav-nio-adapter")
    (synopsis "WebDAV-NIO Adapter")
    (description "Embedded Jetty serving a WebDAV servlet to access resources at a given NIO
path.")
    (license license:agpl3)))

(define (github-source project tag hash)
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/" project "/tar.gz/refs/tags/" tag))
    (file-name (string-append (basename project) "-" tag ".tar.gz"))
    (sha256 (base32 hash))))

(define (prepare-fuse-nio-adapter)
  ;; ServiceLoader selects the Linux implementation without the all-platform aggregator.
  #~(substitute* "src/module-info.java"
      (("requires org\\.cryptomator\\.jfuse;") "requires org.cryptomator.jfuse.api;")))

(define-public java-fuse-nio-adapter
  (package
    (name "java-fuse-nio-adapter")
    (version "6.0.1")
    (source
     (maven-source "org.cryptomator" "fuse-nio-adapter" version
                   "b772a5581f4b2050cd7788597f80304949f067d40c4d09ff49a894a4ac4790fa"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:prepare (prepare-fuse-nio-adapter)))
    (inputs (list java-annotations))
    (propagated-inputs (list java-caffeine java-integrations-api java-jfuse-api
                             java-slf4j-api))
    (home-page "https://github.com/cryptomator/fuse-nio-adapter")
    (synopsis "FUSE-NIO-Adapter")
    (description "Access resources at a given NIO path via FUSE.")
    (license license:agpl3)))

(define (prepare-bc name bc)
  (let* ((siv? (string=? name "siv-mode"))
         (prefix (if siv? "org.cryptomator.siv.org.bouncycastle"
                     "org.cryptomator.cryptolib.shaded.bouncycastle"))
         (destination (string-append "private/" (string-join (string-split prefix #\.) "/"))))
    #~(begin
        ;; javac compiles only the referenced Bouncy Castle classes.
        (mkdir-p #$destination)
        (apply invoke "tar" "xf" #$bc "-C" #$destination "--strip-components=7" "--wildcards"
               (map (lambda (part) (string-append "*/" part "/src/main/java/org/bouncycastle/*.java"))
                    '#$(if siv? '("core") '("core" "prov" "util" "pkix"))))
        (substitute* (append (find-files "private" "\\.java$") (find-files "src/main/java" "\\.java$"))
          (("org\\.cryptomator\\.siv\\.org\\.bouncycastle|org\\.bouncycastle" match)
           (if (string-prefix? "org.cryptomator.siv." match) match #$prefix)))
        (copy-file #$(if siv? "src/main/java9/module-info.java" "src/main/java22/module-info.java")
                   "src/main/java/module-info.java")
        (substitute* "src/main/java/module-info.java"
          (("requires static org.bouncycastle.*") "")
          (("requires org.slf4j;" match)
           (if #$siv? match "requires org.slf4j; requires java.logging;")))
        (substitute* "build.xml"
          (("<javac ") "<javac sourcepath=\"src/main/java:private\" ")))))

(define (prepare-cryptofs processor)
  (define processor-path
    (cons processor (map cadr (package-transitive-propagated-inputs processor))))
  #~(begin
      ;; The Java-only Dagger processor recognizes javax.inject. Generate
      ;; from a temporary view, then compile the original Jakarta sources.
      (copy-recursively "src/main/java" "processor-view")
      (substitute* (find-files "processor-view" "\\.java$")
        (("jakarta\\.inject\\.") "javax.inject."))
      (apply invoke "javac" "--module-path" (getenv "CLASSPATH") "-proc:only"
             "-processorpath"
             (string-join
              (search-path-as-list '("lib/m2") (list #$@processor-path)
                                   #:type 'regular #:pattern "\\.jar$")
              ":")
             "-processor" "dagger.internal.codegen.ComponentProcessor"
             "-s" "src/main/java" "-d" "processor-classes"
             (find-files "processor-view" "\\.java$"))))

(define* (vault-library artifact version hash license prepare
                        #:key (inputs '()) (propagated-inputs '()))
  (define coordinate (string-append "org/cryptomator/" artifact "/" version "/" artifact "-" version ".jar"))
  (package
    (name (string-append "java-" artifact))
    (version version)
    (source (github-source (string-append "cryptomator/" artifact) version hash))
    (build-system ant-build-system)
    (inputs inputs)
    (propagated-inputs propagated-inputs)
    (arguments
     (java-library-arguments
      this-package coordinate #:source-dir "src/main/java"
      #:prepare
      #~(begin
          (when (file-exists? "src/main/resources")
            (copy-recursively "src/main/resources" "build/classes"))
          #$prepare)))
    (home-page (string-append "https://github.com/cryptomator/" artifact))
    (synopsis (string-append "Cryptomator " artifact " library"))
    (description (string-append "This package provides the " artifact " library for Cryptomator."))
    (license license)))

(define-public java-siv-mode
  (vault-library
   "siv-mode" "1.6.1" "1i91f7psibnilpkf3b81w5g17w485dkp2mjyr3mad1f4rhwq2ph4"
   license:expat
   (prepare-bc "siv-mode"
               (github-source "bcgit/bc-java" "r1rv80"
                              "08jyh1cghdnns853wq5kz0mx90dmwpa4pg9f36fsl1svdgx1c0bg"))
   #:inputs (list java-annotations)))

(define-public java-cryptolib
  (vault-library
   "cryptolib" "2.2.2" "08l5mnhdgl8q2pjknrymsrzy4iy7cna152254n9gy41wpaisl3p6"
   license:agpl3
   (prepare-bc "cryptolib"
               (github-source "bcgit/bc-java" "r1rv83"
                              "0v2v6rnj6dbwkwpn6sakjbm0hmgr191has2q7wsfirladzc7r75n"))
   #:propagated-inputs (list java-siv-mode java-gson java-guava java-slf4j-api)))

(define-public java-cryptofs
  (vault-library
   "cryptofs" "2.10.0" "1lsxcdn2m5ma6mvqmpmlqad4jiwbl8dfd6wfmdk9n0p86hl87i4a"
   license:agpl3 (prepare-cryptofs java-dagger-compiler)
   #:propagated-inputs (list java-cryptolib java-dagger java-jakarta-inject-api
                             java-auth0-jwt java-caffeine)))
