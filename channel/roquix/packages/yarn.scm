(define-module (roquix packages yarn)
  #:use-module (gnu packages node)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (roquix build-system node))

(define-public yarn-classic
  (package
    (name "yarn-classic")
    (version "1.22.22")
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeload.github.com/yarnpkg/yarn/tar.gz/v" version))
              (file-name (string-append name "-" version ".tar.gz"))
              (sha256 (base32 "1f1yimak28b490wl37jw8qlcrlyqaw36i2v202ifgpk9fnahpla7"))))
    (build-system gnu-build-system)
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (replace 'build
                 (lambda* (#:key inputs #:allow-other-keys)
                   (setenv "HOME" (getcwd))
                   (mkdir "deps")
                   (with-directory-excursion "deps"
                     (copy-file #$(local-file (canonicalize-path (search-path %load-path
                                     "roquix/packages/yarn/package-lock.json"))) "package-lock.json")
                     (invoke "node" "-e" "require('fs').writeFileSync('package.json',JSON.stringify(require('./package-lock.json').packages['']))")
                     (invoke (string-append (assoc-ref inputs "node-install") "/libexec/install")))
                   (rename-file "deps/node_modules" "node_modules")
                   (copy-file #$(local-file (canonicalize-path (search-path %load-path
                                  "roquix/packages/yarn/build.cjs"))) "build.cjs")
                   (substitute* "src/cli/commands/install.js" (("this.checkUpdate\\(\\);") ""))
                   (invoke "node" "build.cjs")))
               (replace 'check
                 (lambda _ (invoke "node" "bin/yarn.js" "--version")))
               (replace 'install
                 (lambda _
                   (let ((dir (string-append #$output "/lib/yarn")))
                     (for-each (lambda (file) (copy-recursively file (string-append dir "/" file)))
                               '("bin" "lib" "package.json" "node_modules" "LICENSE"))
                     (mkdir-p (string-append #$output "/bin"))
                     (symlink (string-append dir "/bin/yarn.js") (string-append #$output "/bin/yarn"))))))))
    (native-inputs (append (node-inputs 'yarn-classic #:module '(roquix packages yarn inputs)
                                        #:install-flags #~'("--legacy-peer-deps"))
                           (list (list "node" node-lts))))
    (home-page "https://classic.yarnpkg.com/")
    (synopsis "JavaScript package manager")
    (description "Yarn Classic installs JavaScript dependencies from lockfiles.")
    (license license:bsd-2)))
