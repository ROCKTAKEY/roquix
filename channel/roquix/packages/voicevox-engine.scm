(define-module (roquix packages voicevox-engine)
  #:use-module (gcrypt base16)
  #:use-module (gnu packages audio)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages check)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages containers)
  #:use-module (gnu packages mpi)
  #:use-module (gnu packages python)
  #:use-module (gnu packages python-build)
  #:use-module (gnu packages python-web)
  #:use-module (gnu packages python-xyz)
  #:use-module (gnu packages gcc)
  #:use-module (roquix build-system container-launcher)
  #:use-module (guix build-system pyproject)
  #:use-module (guix build-system trivial)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module ((nonguix licenses) #:prefix nonfree:)
  #:use-module (roquix packages voicevox-core)
  #:use-module (roquix packages voicevox native))

(define engine-version "0.26.2")

(define cpu-release
  (origin
    (method url-fetch)
    (uri (string-append "https://github.com/VOICEVOX/voicevox_engine/releases/download/"
                        engine-version "/voicevox_engine-linux-cpu-x64-"
                        engine-version ".7z.001"))
    (sha256 (base32 "1h169ipayf7zj2lm155hmrvmi2ff48x58f0mfccdj33h0bg36dj8"))))

;; The release pairs speaker metadata and usage terms with the exact model
;; set supported by its inference libraries.
(define cpu-resources-archive-tree
  (computed-file
   (string-append "voicevox-engine-cpu-resources-" engine-version)
   (with-imported-modules '((guix build utils))
     #~(begin
         (use-modules (guix build utils))
         (mkdir #$output)
         (chdir #$output)
         (invoke #$(file-append 7zip "/bin/7z") "x" #$cpu-release
                 "linux-cpu-x64/model" "linux-cpu-x64/resources"
                 "linux-cpu-x64/engine_manifest.json"
                 "linux-cpu-x64/engine_internal/pyopenjtalk/open_jtalk_dic_utf_8-1.11")))))

(define cpu-resources (file-append cpu-resources-archive-tree "/linux-cpu-x64"))

(define engine-hwloc
  ;; pyhwloc 3.0.1 uses this revision's v3 CPU-kind API.
  (hidden-package
   (package
     (inherit hwloc)
     (name "voicevox-hwloc")
     (version "3.0.0a1-a8102be")
     (source
      (origin
        (method url-fetch)
        (uri (string-append "https://codeload.github.com/open-mpi/hwloc/tar.gz/"
                            "a8102be90a41b84eee07783b8687098653842894"))
        (file-name (string-append name "-" version ".tar.gz"))
        (sha256 (base32 "164m4d2xsiq6i8ixk803k2vx7czv63smdv44y2nha3y9wzpifvf9"))))
     (outputs '("out"))
     (inputs '())
     (propagated-inputs '())
     (arguments
      (list #:configure-flags
            #~(list "--disable-opencl" "--disable-cairo" "--disable-libxml2")
            #:phases
            #~(modify-phases %standard-phases
                (replace 'check
                  (lambda _
                    (invoke "utils/hwloc/hwloc-calc" "--input" "core:2 pu:2"
                            "--number-of" "pu" "all")))))))))

(define python-pyworld
  (package
    (name "python-pyworld")
    (version "0.3.5")
    (source
     (origin
       (method url-fetch)
       (uri (pypi-uri "pyworld" version))
       (sha256 (base16-string->bytevector
                "1b93e53cddb67a0e4faa34d6cf919ac6c662feb1c8c0ed901d71b595ab396aa3"))))
    (build-system pyproject-build-system)
    (native-inputs (list python-cython python-wheel))
    (propagated-inputs (list python-numpy python-setuptools))
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (replace 'check
                 (lambda _
                   ;; The sdist omits the upstream Python test suite.
                   (with-directory-excursion "/tmp"
                     (invoke "python" "-c"
                             "import pyworld; assert pyworld.get_cheaptrick_fft_size(16000) > 0")))))))
    (home-page "https://github.com/JeremyCCHsu/Python-Wrapper-for-World-Vocoder")
    (synopsis "Python bindings for the WORLD vocoder")
    (description "PyWorld provides speech analysis and synthesis using WORLD.")
    (license (list license:expat license:bsd-3))))

(define python-pyhwloc
  (package
    (name "python-pyhwloc")
    (version "3.0.1")
    (source
     (origin
       (method url-fetch)
       (uri (pypi-uri "pyhwloc" version))
       (sha256 (base16-string->bytevector
                "7a068f72d6ed15708bd507f062017c6f3da7d778d748958e3702a0759070cca8"))))
    (build-system pyproject-build-system)
    (native-inputs (list cmake-minimal python-hatchling python-packaging python-pytest))
    (inputs (list engine-hwloc))
    (arguments
     (list #:configure-flags
           #~(list (cons "hwloc-root-dir" #$engine-hwloc)
                   (cons "with-cuda" "False"))
           #:test-flags #~(list "tests/test_bitmap.py" "tests/test_cpukinds.py")
           #:phases
           #~(modify-phases %standard-phases
               (add-after 'unpack 'locate-hwloc
                 (lambda _
                   (substitute* "src/pyhwloc/hwloc/lib.py"
                     (("find_library\\(_get_libname\\(\"hwloc\"\\)\\)")
                      (string-append "'" #$engine-hwloc "/lib/libhwloc.so'"))))))))
    (home-page "https://github.com/open-mpi/pyhwloc")
    (synopsis "Python bindings for hardware locality")
    (description "Pyhwloc exposes the CPU topology and binding interfaces of hwloc.")
    (license license:bsd-3)))

(define python-voicevox-pyopenjtalk
  (package
    (name "python-voicevox-pyopenjtalk")
    (version "0.1.dev251+g74703b034")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
             (url "https://github.com/VOICEVOX/pyopenjtalk")
             (commit "74703b034dd90a1f199f49bb70bf3b66b1728a86")
             (recursive? #t)))
       (file-name (git-file-name name version))
       (sha256 (base32 "010hi73945idy47irhxhwzdxjykjwg3bjywkqypd441aa6hihiai"))))
    (build-system pyproject-build-system)
    (native-inputs (list cmake-minimal python-cython python-pytest
                         python-setuptools python-setuptools-scm python-wheel))
    (propagated-inputs (list python-numpy python-tqdm))
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (add-after 'unpack 'configure-open-jtalk
                 (lambda _
                   ;; The release checkout has no Git metadata for setuptools-scm
                   ;; to discover the bundled HTS voice and its license.
                   (let ((port (open-file "MANIFEST.in" "a")))
                     (display "\nrecursive-include pyopenjtalk/htsvoice *\n" port)
                     (close-port port))
                   (setenv "SETUPTOOLS_SCM_PRETEND_VERSION" #$version)
                   (setenv "CMAKE_POLICY_VERSION_MINIMUM" "3.5")))
               (add-after 'install 'install-dictionary
                 (lambda* (#:key inputs outputs #:allow-other-keys)
                   (symlink #$(file-append cpu-resources
                               "/engine_internal/pyopenjtalk/open_jtalk_dic_utf_8-1.11")
                            (string-append (site-packages inputs outputs)
                                           "/pyopenjtalk/open_jtalk_dic_utf_8-1.11")))))))
    (home-page "https://github.com/VOICEVOX/pyopenjtalk")
    (synopsis "VOICEVOX Python bindings for Open JTalk")
    (description "These bindings provide the Japanese text analysis and
pronunciation features used by VOICEVOX.")
    (license (list license:expat license:bsd-3 license:cc-by3.0))))

(define voice-model-terms
  (origin
    (method url-fetch)
    (uri (string-append "https://raw.githubusercontent.com/VOICEVOX/voicevox_vvm/"
                        "0.17.1/TERMS.txt"))
    (file-name "voicevox-model-0.17.1-TERMS.txt")
    (sha256 (base32 "0fn868fpbhzghcybw1i2kl2nanf8affs7z78hqv2xy0ynfcay34w"))))

(define engine-payload
  (package
    (name "voicevox-engine")
    (version engine-version)
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://codeload.github.com/VOICEVOX/"
                           "voicevox_engine/tar.gz/refs/tags/" version))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256 (base32 "04bmmxrm6y56qr1x97k4pwnrmcz7lj9f97zz93fc2ax1fy69gwyn"))))
    (build-system gnu-build-system)
    (supported-systems '("x86_64-linux"))
    (inputs
     (list python bash-minimal python-pyworld python-pyhwloc
           python-voicevox-pyopenjtalk voicevox-core voicevox-onnxruntime
           voicevox-kanalizer
           python-fastapi python-uvicorn python-pydantic python-numpy
           python-soxr python-soundfile python-semver python-multipart
           python-platformdirs python-jinja2 python-pyyaml python-tqdm
           python-setuptools))
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (replace 'configure
            (lambda _
              ;; Guix's CPython 3.12 uses parentheses for multiple exceptions.
              (substitute* "voicevox_engine/core/core_wrapper.py"
                (("except OSError, TypeError:") "except (OSError, TypeError):"))
              (substitute* "voicevox_engine/tts_pipeline/njd_feature_processor.py"
                (("-> NjdFeature:") "-> 'NjdFeature':"))))
          (delete 'build)
          (replace 'install
            (lambda _
              (define app (string-append #$output "/share/voicevox-engine"))
              (define bin (string-append #$output "/bin"))
              (define doc
                (string-append #$output "/share/doc/voicevox-engine-" #$version))
              (copy-recursively "voicevox_engine" (string-append app "/voicevox_engine"))
              (substitute* (string-append app "/voicevox_engine/__init__.py")
                (("\"latest\"") (string-append "\"" #$version "\"")))
              (install-file "run.py" app)
              (install-file "LGPL_LICENSE" doc)
              (for-each (lambda (file)
                          (symlink (string-append #$cpu-resources "/" file)
                                   (string-append app "/" file)))
                        '("engine_manifest.json" "resources" "model"))
              (symlink #$(file-append voicevox-core "/lib/libvoicevox_core.so")
                       (string-append app "/libvoicevox_core.so"))
              (symlink #$(file-append voicevox-onnxruntime
                                      "/lib/libvoicevox_onnxruntime.so")
                       (string-append app "/libvoicevox_onnxruntime.so"))
              (symlink #$(file-append voicevox-onnxruntime
                                      "/share/doc/voicevox-onnxruntime/TERMS.txt")
                       (string-append doc "/ONNX-Runtime-TERMS.txt"))
              (symlink #$voice-model-terms (string-append doc "/voice-model-TERMS.txt"))
              ;; The installed command shares the release engine’s user dictionary.
              (substitute* (string-append app "/voicevox_engine/utility/path_utility.py")
                (("app_name = \"voicevox-engine-dev\"") "app_name = \"voicevox-engine\""))
              (mkdir-p bin)
              (call-with-output-file (string-append bin "/voicevox-engine")
                (lambda (port)
                  (format port "#!~a
export VV_MODELS_ROOT_DIR=~a/model
export GUIX_PYTHONPATH=~a
unset PYTHONPATH
export LD_LIBRARY_PATH=~a:~a
exec ~a ~a/run.py \"$@\"
"
                          #$(file-append bash-minimal "/bin/sh") app
                          (getenv "GUIX_PYTHONPATH") app
                          (string-append #$gcc:lib "/lib")
                          #$(file-append python "/bin/python3") app)))
              (chmod (string-append bin "/voicevox-engine") #o555)))
          (delete 'check)
          (add-after 'install 'check
            (lambda _
              (setenv "HOME" (getcwd))
              (invoke "python3"
                      #$(local-file
                         (canonicalize-path
                          (search-path %load-path
                                       "roquix/packages/voicevox/check-engine.py")))
                      (string-append #$output "/bin/voicevox-engine") #$version))))))
    (home-page "https://github.com/VOICEVOX/voicevox_engine")
    (synopsis "Japanese speech and singing synthesis engine")
    (description "VOICEVOX Engine serves the speech and singing HTTP API with
CPU inference.  The inference models and speaker resources carry their own
terms, available through the engine manifest and speaker information endpoints.")
    (license
     (list license:lgpl3
           (nonfree:nonfree (origin-uri voice-model-terms))
           (nonfree:nonfree
            (string-append "https://github.com/VOICEVOX/voicevox_resource/blob/"
                           "0.26.1/engine/engine_manifest_assets/terms_of_service.md")
            "Engine resources and character information.")))))

(define-public voicevox-engine-payload (hidden-package engine-payload))

(define engine-container
  (package
    (inherit engine-payload)
    (name "voicevox-engine-container")
    (source #f)
    (build-system container-launcher-build-system)
    (inputs '())
    (native-inputs '())
    (arguments
     (list #:payload engine-payload
           #:executable "voicevox-engine"
           #:network? #f
           #:share '(((environment "VOICEVOX_ENGINE_DATA") . "/data/voicevox-engine"))
           #:set-environment '(("XDG_DATA_HOME" . "/data"))))))

(define-public voicevox-engine
  (package
    (inherit engine-container)
    (name "voicevox-engine")
    (build-system trivial-build-system)
    (arguments
     (list #:modules '((guix build utils))
           #:builder
           #~(begin
               (use-modules (guix build utils))
               (let ((bin (string-append #$output "/bin"))
                     (share (string-append #$output "/share")))
                 (mkdir-p bin)
                 (mkdir-p share)
                 (symlink #$(file-append engine-payload "/share/doc")
                          (string-append share "/doc"))
                 ;; Guix waits for the namespace init process. Forward termination
                 ;; to the whole group so the standalone engine also stops.
                 (call-with-output-file (string-append bin "/voicevox-engine")
                   (lambda (port)
                     (format port "#!~a
set -eu
export VOICEVOX_ENGINE_DATA=\"${XDG_DATA_HOME:-${HOME:?}/.local/share}/voicevox-engine\"
~a -p -m 700 -- \"$VOICEVOX_ENGINE_DATA\"
exec ~a -s -g -- ~a \"$@\"
" #$(file-append bash-minimal "/bin/sh")
  #$(file-append coreutils "/bin/mkdir")
  #$(file-append tini "/bin/tini")
  #$(file-append engine-container "/bin/voicevox-engine"))))
                 (chmod (string-append bin "/voicevox-engine") #o555)))))))
