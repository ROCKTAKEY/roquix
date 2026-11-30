(define-module (roquix packages agent-browser)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix download)
  #:use-module ((roquix packages rust-crates) #:select ())
  #:use-module (guix build-system cargo)
  #:use-module (gnu packages rust)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages node)
  #:use-module (roquix build-system node)
  #:use-module (roquix packages node-xyz)
  #:use-module ((guix licenses) #:prefix license:))

(define-public agent-browser-cli
  (package
    (name "agent-browser")
    (version "0.43.0")
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeload.github.com/vercel-labs/agent-browser/tar.gz/refs/tags/v" version))
              (file-name (string-append name "-" version ".tar.gz"))
              (sha256 (base32 "04w9jd3hw1fgyh8wwwzf480pdaz01zb9k3m9fxwhavsjg4188lpd"))))
    (build-system cargo-build-system)
    (arguments
     (list #:rust rust-1.96 #:install-source? #f
           #:phases #~(modify-phases %standard-phases
                        (add-after 'unpack 'build-dashboard
                          (lambda* (#:key inputs #:allow-other-keys)
                            (with-output-to-file "packages/dashboard/pnpm-lock.yaml"
                              (lambda () (invoke "yq" ".importers = {\".\": .importers.\"packages/dashboard\"}" "pnpm-lock.yaml")))
                            (copy-recursively "patches" "packages/dashboard/patches")
                            (with-directory-excursion "packages/dashboard"
                              (with-output-to-file "pnpm-workspace.yaml"
                                (lambda () (display "packages: ['.']\npatchedDependencies:\n  next@16.3.4: patches/next@16.3.4.patch\n")))
                              (invoke (string-append (assoc-ref inputs "node-install") "/libexec/install"))
                              (substitute* "src/app/layout.tsx"
                                (("import .*Geist .*") "")
                                (("const geist = .*") "")
                                (("<html lang=.*suppressHydrationWarning>") "<>")
                                (("</html>") "</>")
                                (("<body>") "<div className=\"font-sans antialiased\">")
                                (("</body>") "</div>"))
                              (copy-file #$(local-file (search-path %load-path "roquix/packages/agent-browser/build-dashboard.cjs"))
                                         "build-dashboard.cjs")
                              (invoke "node" "build-dashboard.cjs"))))
                        (add-after 'build-dashboard 'enter-cli (lambda _ (chdir "cli")))
                        (replace 'check (lambda _ (invoke "target/release/agent-browser" "--version")))
                        (replace 'install
                          (lambda _ (install-file "target/release/agent-browser"
                                                  (string-append #$output "/bin")))))))
    (native-inputs
     (modify-inputs (node-inputs 'agent-browser-dashboard)
       (append cmake-minimal pkg-config node esbuild-0.28.2
               (@ (gnu packages textutils) yq) (@ (roquix packages pnpm) pnpm))))
    (inputs (cargo-inputs 'agent-browser #:module '(roquix packages rust-crates)))
    (home-page "https://github.com/vercel-labs/agent-browser")
    (synopsis "Browser automation CLI")
    (description "This package provides the Rust command-line browser driver used by Orca.")
    (license license:asl2.0)))
