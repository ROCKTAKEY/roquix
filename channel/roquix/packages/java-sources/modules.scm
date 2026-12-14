;;; JPMS dependencies of both generated and hand-written libraries.
(define-module (roquix packages java-sources modules)
  #:use-module (guix base16)
  #:use-module (guix build-system ant)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (roquix packages java-helpers)
  #:export (module-descriptor))

(define-public java-javafx-base
  (package
    (name "java-javafx-base")
    (version "14")
    (source
     (maven-source "org.openjfx" "javafx-base" version
                   "e9b56b3c0939fd72956970e6f5007965d49819c429d23059ea15c7542801b40c"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package))
    (home-page "https://central.sonatype.com/artifact/org.openjfx/javafx-base")
    (synopsis "Base classes for JavaFX")
    (description "JavaFX Base provides observable properties, bindings and collections.")
    (license license:gpl2)))

(define (module-descriptor url digest)
  (origin
    (method url-fetch)
    (uri url)
    (sha256 (base16-string->bytevector digest))))

(define (prepare-fastdoubleparser)
  ;; Overlay the Java 9 sources and module descriptor on the base sources.
  #~(with-directory-excursion "src"
      (copy-recursively "ch.randelshofer.fastdoubleparser" ".")
      (delete-file-recursively "ch.randelshofer.fastdoubleparser")))

(define (prepare-jackson-core)
  #~(substitute* "src/module-info.java"
      (("module com\\.fasterxml\\.jackson\\.core [{]" header)
       (string-append header "\n    requires ch.randelshofer.fastdoubleparser;"))))

(define-public java-slf4j-api
  (package
    (name "java-slf4j-api")
    (version "2.0.17")
    (source
     (maven-source "org.slf4j" "slf4j-api" version
                   "db0d08d8efa05ad19d174d747bd9d8e68dbb02b596812fe7b3a681656e346694"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:descriptor
                             (module-descriptor
                              "https://raw.githubusercontent.com/qos-ch/slf4j/v_2.0.17/slf4j-api/src/main/java9/module-info.java"
                              "ef63cd3380a9902937bb207345d477ddc7ebfa99380a24e0a09983898e117283")))
    (home-page "http://www.slf4j.org")
    (synopsis "SLF4J API Module")
    (description "The slf4j API.")
    (license license:expat)))

(define-public java-jackson-annotations
  (package
    (name "java-jackson-annotations")
    (version "2.21")
    (source
     (maven-source "com.fasterxml.jackson.core" "jackson-annotations" version
                   "71fe6323d91b16d5d1007fd1e1533fa06bb369abde74f68a42a68c0f8f061a8b"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:descriptor
                             (module-descriptor
                              "https://raw.githubusercontent.com/FasterXML/jackson-annotations/jackson-annotations-2.21/src/moditect/module-info.java"
                              "53cab07d712d25b2e22424d7aa7ecd6766e0350dd1908e51a4b0624e079c831f")))
    (home-page "https://github.com/FasterXML/jackson")
    (synopsis "Jackson-annotations")
    (description "Core annotations used for value types, used by Jackson data binding package.")
    (license license:asl2.0)))

(define-public java-fastdoubleparser
  (package
    (name "java-fastdoubleparser")
    (version "2.0.1")
    (source
     (maven-source "ch.randelshofer" "fastdoubleparser" version
                   "6e8815541cf5123e1dac460946227f1bbb109e0570bbbc4c6a50067bd94b2c38"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:prepare (prepare-fastdoubleparser)))
    (home-page "https://github.com/wrandelshofer/FastDoubleParser")
    (synopsis "ch.randelshofer:fastdoubleparser")
    (description "A Java port of Daniel Lemire's fast_float project.")
    (license license:expat)))

(define-public java-jackson-core
  (package
    (name "java-jackson-core")
    (version "2.21.1")
    (source
     (maven-source "com.fasterxml.jackson.core" "jackson-core" version
                   "50d16c835cd81fd829036d551c73c40196a988dd6c55d00590e3e0bb41deda32"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:descriptor
                             (module-descriptor
                              "https://raw.githubusercontent.com/FasterXML/jackson-core/jackson-core-2.21.1/src/moditect/module-info.java"
                              "15dd6f4b4453978596b0d1f648933ad4bdfe8cfda923aee02701bae616017c9d")
                             #:prepare (prepare-jackson-core)))
    (propagated-inputs (list java-fastdoubleparser))
    (home-page "https://github.com/FasterXML/jackson-core")
    (synopsis "Jackson-core")
    (description "Core Jackson processing abstractions (aka Streaming API), implementation for
JSON.")
    (license license:asl2.0)))

(define-public java-jackson-databind
  (package
    (name "java-jackson-databind")
    (version "2.21.1")
    (source
     (maven-source "com.fasterxml.jackson.core" "jackson-databind" version
                   "f9f1f15b07eed9bc0fa2a3ab0ee0f7e9ebe3c17dd4ea519cc7509625a57777ca"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:descriptor
                             (module-descriptor
                              "https://raw.githubusercontent.com/FasterXML/jackson-databind/jackson-databind-2.21.1/src/moditect/module-info.java"
                              "eb0c0b6eb9f4a278fdeaf8b2746f2f4a42379999c43ad6e7a2604e158a820795")))
    (propagated-inputs (list java-jackson-annotations java-jackson-core))
    (home-page "https://github.com/FasterXML/jackson")
    (synopsis "jackson-databind")
    (description "General data-binding functionality for Jackson: works on core streaming API.")
    (license license:asl2.0)))

(define-public java-jackson-datatype-jsr310
  (package
    (name "java-jackson-datatype-jsr310")
    (version "2.21.1")
    (source
     (maven-source "com.fasterxml.jackson.datatype" "jackson-datatype-jsr310" version
                   "223bd1d0a4a516a9844410b9007dd03467acb872da5e8fbd2a0ca86e911aad35"))
    (build-system ant-build-system)
    (arguments
     (maven-source-arguments this-package
                             #:descriptor
                             (module-descriptor
                              "https://raw.githubusercontent.com/FasterXML/jackson-modules-java8/jackson-modules-java8-2.21.1/datetime/src/moditect/module-info.java"
                              "12e81286941dd33880cb6519fbc304a613bafd1330b442ab1da02c35b3ad4f9b")))
    (propagated-inputs (list java-jackson-annotations java-jackson-core
                             java-jackson-databind))
    (home-page "https://central.sonatype.com/artifact/com.fasterxml.jackson.datatype/jackson-datatype-jsr310")
    (synopsis "Jackson datatype: JSR310")
    (description "Add-on module to support JSR-310 (Java 8 Date & Time API) data types.")
    (license license:asl2.0)))
