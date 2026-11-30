(define-module (roquix packages marp)
  #:use-module (roquix build-system node)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages chromium)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages node))

(define %marp-version "4.5.1")

(define %marp-source
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/marp-team/marp-cli/"
                        "tar.gz/refs/tags/v" %marp-version))
    (file-name (string-append "marp-cli-" %marp-version ".tar.gz"))
    (sha256 (base32 "1fiainr4f5wr18pzis3vj0gd06vibdavndsyrw8vnlg1a1hjzvw7"))))

(define-public marp-cli
  (package
    (name "marp-cli")
    (version %marp-version)
    (source %marp-source)
    (build-system node-lock-build-system)
    ;; The npm snapshot retains platform-selected dependency metadata.
    (supported-systems '("x86_64-linux"))
    (arguments
     (list
      #:node node
      #:modules '((roquix build node-lock-build-system)
                  (guix build utils)
                  (ice-9 textual-ports))
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'install-node-inputs 'check-dependency-sources
            (lambda _
              #$(with-imported-modules '((guix build utils) (roquix build marp) (roquix build node-binaries))
                  #~((@ (roquix build marp) check-marp-build-inputs)
                     "node_modules" #$(node-built-file? 'marp)))))
          (replace 'build
            (lambda _
              (invoke "node" "node_modules/rollup/dist/bin/rollup" "-c")))
          (delete 'check)
          (add-after 'build 'prepare-runtime-dependencies
            #$(npm-runtime-phase #:prune? #t #:omit-optional? #t))
          (replace 'install
            (lambda* (#:key outputs #:allow-other-keys)
              (let* ((out (assoc-ref outputs "out"))
                     (lib (string-append out "/lib/marp-cli"))
                     (bin (string-append out "/bin")))
                (mkdir-p lib)
                (copy-recursively "lib" (string-append lib "/lib"))
                (#$copy-node-runtime "node_modules" (string-append lib "/node_modules"))
                (for-each (lambda (file) (install-file file lib))
                          '("marp-cli.js" "package.json" "LICENSE"))
                (mkdir-p bin)
                (call-with-output-file (string-append bin "/marp")
                  (lambda (port)
                    (format port (string-append "#!~a~%export CHROME_PATH="
                                                "\"${CHROME_PATH:-~a}\"~%"
                                                "exec ~a ~a/marp-cli.js \"$@\"~%")
                            #$(file-append bash-minimal "/bin/bash")
                            #$(file-append ungoogled-chromium "/bin/chromium")
                            #$(file-append node "/bin/node") lib)))
                (chmod (string-append bin "/marp") #o755))))
          (add-after 'install 'check-installed
            (lambda* (#:key tests? outputs #:allow-other-keys)
              (when tests?
                (let ((marp (string-append (assoc-ref outputs "out") "/bin/marp")))
                  (invoke "node"
                          #$(local-file
                             (canonicalize-path
                              (search-path %load-path
                               "roquix/packages/marp/check-installed-quickjs.cjs")))
                          (string-append (assoc-ref outputs "out") "/lib/marp-cli"))
                  (invoke marp "--version")
                  (call-with-output-file "slides.md"
                    (lambda (port)
                      (display (string-append "---\nmarp: true\n---\n"
                                              "# Guix Marp smoke test\n\n"
                                              "---\n\n# Second slide\n")
                               port)))
                  (invoke marp "slides.md" "--output" "slides.html")
                  (unless (string-contains
                           (call-with-input-file "slides.html" get-string-all)
                           "Guix Marp smoke test")
                    (error "Marp did not render the slide content")))))))))
    (native-inputs (node-inputs 'marp))
    (inputs (list node bash-minimal ungoogled-chromium))
    (home-page "https://marp.app/")
    (synopsis "Create slide decks from Markdown")
    (description
     "Marp CLI converts Markdown presentations into HTML, PDF, PowerPoint,
and images using the Marp slide framework.  It supports themes, live previews,
and a local presentation server.")
    (license license:expat)))
