(define-module (roquix packages pi)
  #:use-module (roquix build-system node)
  #:use-module (gnu packages base)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages node)
  #:use-module (gnu packages node-xyz)
  #:use-module (gnu packages xorg)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages))

(define pi-version "1.6.0")

(define pi-workspaces
  '("telemetry" "schema" "tui" "codemode" "mcp" "ai" "agent" "coding-agent"))

(define pi-source
  (origin
    (method url-fetch)
    (uri (string-append "https://github.com/earendil-works/pi/releases/download/v"
                        pi-version "/pi-" pi-version "-source.tar.gz"))
    (sha256 (base32 "0gj1vkg4kk57h3yhbwi3zza353l1wsnvc2r2kdi17rw4iql9wl8l"))))

(define pi-tui-linux
  (package
    (name "pi-tui-linux")
    (version pi-version)
    (source pi-source)
    (build-system gnu-build-system)
    (inputs (list libxcb))
    (arguments
     (list #:tests? #f
           #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (replace 'build
                 (lambda _
                   (chdir "packages/tui/native/linux")
                   (mkdir "build")
                   (copy-file "build.sh" "build/build.sh")
                   (symlink "../src" "build/src")
                   (setenv "CC" "gcc")
                   (invoke "bash" "build/build.sh")))
               (replace 'install
                 (lambda _
                   (copy-recursively "build/prebuilds" (string-append #$output "/lib/pi-tui")))))))
    (home-page "https://github.com/earendil-works/pi")
    (synopsis "Linux platform helper for Pi's terminal UI")
    (description "This Node addon provides X11 clipboard access for Pi.")
    (license license:expat)))

(define-public pi-coding-agent
  (package
    (name "pi-coding-agent")
    (version pi-version)
    (source pi-source)
    (supported-systems '("x86_64-linux"))
    (build-system node-lock-build-system)
    (native-inputs
     (modify-inputs (node-inputs 'pi)
       (prepend node-typescript)))
    (inputs (list node-lts pi-tui-linux))
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (replace 'build
            (lambda _
              (for-each
               (lambda (workspace)
                 (with-directory-excursion (string-append "packages/" workspace)
                   (invoke "tsc" "-p" "tsconfig.build.json" "--noCheck")))
               '#$pi-workspaces)
              (copy-recursively "packages/ai/src/providers/data" "packages/ai/dist/providers/data")
              (with-directory-excursion "packages/coding-agent"
                (invoke "npm" "run" "copy-assets"))
              (invoke "node" "scripts/build-coding-agent-bundle.mjs")))
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (invoke "node" "packages/ai/scripts/check-model-data.ts"))))
          (add-before 'install 'install-runtime-dependencies
            #$(npm-runtime-phase #:workspaces '("packages/coding-agent")))
          (replace 'install
            (lambda _
              (let ((lib (string-append #$output "/lib/pi"))
                    (bin (string-append #$output "/bin")))
                (mkdir-p lib)
                (mkdir-p bin)
                (#$copy-node-runtime "node_modules" (string-append lib "/node_modules"))
                (for-each
                 (lambda (workspace)
                   (with-directory-excursion (string-append "packages/" workspace)
                     (let ((dest (string-append lib "/packages/" workspace)))
                       (mkdir-p dest)
                       (for-each (lambda (path)
                                   (when (file-exists? path)
                                     (#$copy-node-runtime path (string-append dest "/" path))))
                                 '("dist" "package.json" "node_modules" "README.md"
                                   "CHANGELOG.md" "docs" "examples" "schemas")))))
                 '#$pi-workspaces)
                (mkdir-p (string-append lib "/packages/tui/native/linux"))
                (symlink #$(file-append pi-tui-linux "/lib/pi-tui")
                                  (string-append lib "/packages/tui/native/linux/prebuilds"))
                (let ((cli (string-append lib "/packages/coding-agent/dist/bundle/cli.js")))
                  (substitute* cli (("#!/usr/bin/env node") (string-append "#!" #$node-lts "/bin/node")))
                  (chmod cli #o755)
                  (symlink cli (string-append bin "/pi"))))))
          (add-after 'install 'check-installed
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                ;; Even --help consults project trust and takes a lock under ~/.pi.
                (setenv "HOME" (getenv "TMPDIR"))
                (invoke (string-append #$output "/bin/pi") "--version")
                (invoke (string-append #$output "/bin/pi") "--help")))))))
    (home-page "https://github.com/earendil-works/pi")
    (synopsis "Terminal coding agent")
    (description "Pi provides an interactive coding assistant with file editing,
shell tools, extensions, and persistent sessions.")
    (license license:expat)))
