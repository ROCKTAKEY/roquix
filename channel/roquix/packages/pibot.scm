(define-module (roquix packages pibot)
  #:use-module (guix base16)
  #:use-module (roquix build-system wasm)
  #:use-module (roquix build-system node)
  #:use-module (guix download)
  #:use-module (gnu packages gnupg)
  #:use-module (guix modules)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages web)
  #:use-module (gnu packages xorg)
  #:use-module (gnu packages xdisorg)
  #:use-module (gnu packages node)
  #:use-module (gnu packages nss)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages version-control)
  #:use-module (gnu packages networking)
  #:use-module (gnu packages virtualization)
  #:use-module (nongnu packages electron)
  #:use-module (gnu packages java)
  #:use-module (gnu packages python)
  #:use-module (roquix packages node-wasm)
  #:use-module (roquix packages wasm)
  #:use-module ((roquix packages node-xyz) #:select (esbuild-0.28.2))
  #:use-module ((roquix packages pnpm) #:prefix roquix:))

(define %version "0.0.3")

(define %source
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/w01fb0ss/PiBot/tar.gz/refs/tags/v"
                        %version))
    (file-name (string-append "pibot-" %version ".tar.gz"))
    (sha256 (base32 "1a812b3lazzywkmxivzjqx12cllp580hgqqmaxsym5ivpa5cl7gx"))))

(define (channel-file path)
  (local-file (canonicalize-path (search-path %load-path
                                              (string-append "roquix/packages/" path)))))

(define %prepare-modules (channel-file "pibot/prepare-modules.py"))

(define %electron
  (package
    (inherit electron-41)
    (version "44.7.0")
    (source (origin
              (method url-fetch/zipbomb)
              (uri (string-append "https://github.com/electron/electron/releases/download/v"
                                  version "/electron-v" version "-linux-x64.zip"))
              (sha256 (base16-string->bytevector
                       "3ae7d5bdad61c664486c6ab61361dd084d064c8c08af8d13a687096e18ce555a"))))))

(define %sandbox-runtime-source
  (origin
    (method url-fetch)
    (uri "https://codeload.github.com/anthropics/sandbox-runtime/tar.gz/v0.0.81")
    (file-name "sandbox-runtime-0.0.81.tar.gz")
    (sha256 (base32 "1wsq1vp6p48pr1cxr0gwcmcwxa9jmmhhmrqaly108rjvk4k49k9n"))))

(define (upstream-tarball project revision hash)
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/" project "/tar.gz/" revision))
    (file-name (string-append (basename project) "-" revision ".tar.gz"))
    (sha256 (base32 hash))))

(define (undici-archive version hash)
  (package
    (inherit undici-source-archive)
    (version version)
    (source (upstream-tarball "nodejs/undici" (string-append "v" version) hash))))

(define vite-module-lexer
  (package
    (inherit es-module-lexer-wasm)
    (version "1.7.0")
    (source (upstream-tarball "guybedford/es-module-lexer" version
                              "0maaqrhykpsc7bhvrw7a4n8gyypz08sz9smxij22pvpp8s8pmiap"))
    (build-system wasi-clang-build-system)
    (native-inputs (list node-latest))
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (replace 'build
                 (lambda _
                   (apply invoke "clang"
                          (append (string-split (getenv "WASM_CFLAGS") #\space)
                                  '("src/lexer.c" "-nostartfiles" "-Oz" "-o" "lexer.wasm"
                                    "-Wl,-z,stack-size=13312,--no-entry,--compress-relocations,--strip-all")
                                  (map (lambda (symbol) (string-append "-Wl,--export=" symbol))
                                       (string-split "parse sa e ri re is ie it ss ip se ai id es ee els ele f ms __heap_base" #\space))))))
               (replace 'check
                 (lambda _
                   (invoke "node" "-e" "new WebAssembly.Module(require('fs').readFileSync('lexer.wasm'))")))
               (replace 'install
                 (lambda _ (install-file "lexer.wasm" #$output))))))))

(define %module-inputs
  (list
   (cons "node" node-latest)
   (cons "ooxml" office-open-xml-viewer-wasm)
   (cons "sandbox-runtime" %sandbox-runtime-source)
   (cons "tree-sitter-script" (channel-file "pibot/build-web-tree-sitter.mjs"))
   (cons "tree-sitter-source"
         (upstream-tarball "tree-sitter/tree-sitter" "v0.27.1"
                           "0czky2hkybrchfccvhmynknf9liz88iach1j4j6f2yzbv7ad6b4q"))
   (cons "esbuild-0.28.2" esbuild-0.28.2)
   (cons "lexer-1.7" vite-module-lexer)
   (cons "lexer-source" (upstream-tarball "guybedford/es-module-lexer" "2.3.2" "0lr85ljdmk5nq7kmz7d6vflkagbzxx4cqj7vsmmis4gpwdcs4sc3"))
   (cons "lexer-2"
         (package
           (inherit es-module-lexer-wasm)
           (version "2.3.2")
           (source (upstream-tarball "guybedford/es-module-lexer" version "0lr85ljdmk5nq7kmz7d6vflkagbzxx4cqj7vsmmis4gpwdcs4sc3"))))
   (cons "undici-6.29.0" (undici-archive "6.29.0" "1z7x2waglmn8dard516xmy6v7dk2dn0rlqsa2kvigny8622nrpf8"))
   (cons "undici-7.30.0" (undici-archive "7.30.0" "0nl4ymjb2g7pmkh33l5wlgl18wgkvgm4d082pr7jlvy2lab6a19c"))
   (cons "undici-8.10.2" (undici-archive "8.10.2" "02vm243igzxycna90q5sc7gi9fvb7d7i31v59n0szvids36qhjv2"))))

(define-public pibot
  (package
    (name "pibot")
    (version %version)
    (source %source)
    (build-system node-emscripten-build-system)
    (supported-systems '("x86_64-linux"))
    (native-inputs
     (modify-inputs
         (node-inputs 'pibot
                      #:manager #~(list #$(file-append roquix:pnpm "/bin/pnpm"))
                      #:workspaces '("@pibot/desktop..." "pibot" "./apps/plugins/*..."))
       (prepend roquix:pnpm patchelf libxcb libseccomp python (list openjdk25 "jdk"))))
    (arguments
     (list
      #:node node-latest
      #:phases
      #~(modify-phases %standard-phases
          (delete (quote strip))
          (add-before 'install-node-inputs 'select-linux
            (lambda _
              (substitute* "pnpm-workspace.yaml"
                (("os: \\[darwin, win32, linux\\]") "os: [linux]")
                (("cpu: \\[x64, arm64\\]") "cpu: [x64]"))))
          (add-after 'install-node-inputs 'prepare-desktop
            (lambda _
              (setenv "HOME" (getcwd))
              (setenv "pnpm_config_pm_on_fail" "ignore")
              (setenv "npm_config_manage_package_manager_versions" "false")
              ;; electron-builder uses pnpm exec to locate the workspace root.
              (let ((port (open-file "pnpm-workspace.yaml" "a")))
                (display "\nverifyDepsBeforeRun: false\n" port)
                (close-port port))
              (setenv "LD_LIBRARY_PATH" (string-append #$gcc:lib "/lib"))
              #$(with-extensions (list guile-gcrypt)
                  (with-imported-modules
                      (source-module-closure '((roquix build node-binaries))
                                             #:select? (lambda (name) (memq (car name) '(guix roquix))))
                    #~(let ((built? #$(node-built-file? 'pibot)))
                        (for-each
                         (lambda (file)
                           (when (and (or ((@ (ice-9 regex) string-match) "\\.(jar|dll|exe|node|nupkg|map)$" file)
                                          ((@ (roquix build node-binaries) compiled-code?) file))
                                      (not (built? file)))
                             (delete-file file)))
                         (find-files "node_modules"
                                     (lambda (_ st) (eq? 'regular (stat:type st))))))))
              ;; The release packager writes the security fuses into Electron.
              (copy-recursively #$(file-append %electron "/share/electron")
                       "apps/desktop/node_modules/electron/dist")
              (chmod "apps/desktop/node_modules/electron/dist/electron" #o755)
              (mkdir-p "node_modules/pibot-build-hashes")
              (copy-file #$(channel-file "hermes/js-hashes.cjs")
                         "node_modules/pibot-build-hashes/index.js")
              (call-with-output-file "node_modules/pibot-build-hashes/package.json"
                (lambda (port) (display "{\"name\":\"pibot-build-hashes\",\"dependencies\":{\"xxhashjs\":\"0.2.2\",\"js-md4\":\"0.3.2\"}}" port)))
              (invoke #$(file-append (cadar (node-inputs 'hermes-hash
                                              #:directory "node_modules/pibot-build-hashes"
                                              #:lockfile "package-lock.json")) "/libexec/install"))
              (invoke "node" "node_modules/pibot-build-hashes/index.js")
              (invoke "python3" #$%prepare-modules
                      #$@(map (lambda (input)
                                #~(string-append #$(car input) "=" #$(cdr input)))
                              %module-inputs))
              (let ((ffmpeg "apps/desktop/node_modules/electron/dist/libffmpeg.so"))
                (chmod ffmpeg #o755)
                (invoke "patchelf" "--add-rpath"
                        (string-append #$gcc:lib "/lib:" #$glibc "/lib") ffmpeg))
              ;; Pi Bot selects trusted system programs by absolute path.
              (with-directory-excursion "packages/execution/src"
                (substitute* '("command/process-tree.ts" "sandbox/sandbox-host.ts")
                  (("/bin/ps") #$(file-append procps "/bin/ps")))
                (substitute* '("command/environment.ts" "command/command-paths.ts"
                               "connectors/stdio-host.ts" "sandbox/sandbox-host.ts")
                  (("\"/bin/bash\"")
                   (string-append "\"" #$(file-append bash "/bin/bash") "\"")))
                ;; Commands receive a fresh environment. Give HTTPS clients
                ;; the Guix CA bundle inside that environment.
                (substitute* "command/environment.ts"
                  (("    TERM: ")
                   (string-append "    SSL_CERT_FILE: '" #$(file-append nss-certs-for-test "/etc/ssl/certs/ca-certificates.crt")
                                  "',\n    CURL_CA_BUNDLE: '" #$(file-append nss-certs-for-test "/etc/ssl/certs/ca-certificates.crt")
                                  "',\n    TERM: ")))
                (substitute* "git/git-program.ts"
                  (("/usr/bin/git") #$(file-append git "/bin/git")))
                (substitute* "listeners/linux-forward.ts"
                  (("/usr/bin/socat") #$(file-append socat "/bin/socat"))))
              (substitute* "apps/desktop/scripts/package/prepare-resources.mjs"
                (("await prepareNodeHelper\\(desktop, context.electronPlatformName, arch, binDirectory\\);")
                 (string-append "await copyFile('" #$(file-append node-latest "/bin/node")
                                "', join(binDirectory, 'node')); await copyFile('"
                                #$(file-append node-latest (string-append "/share/doc/node-"
                                                                  (package-version node-latest) "/LICENSE"))
                                "', join(binDirectory, 'node-LICENSE'));")))))
          (replace 'build
            (lambda _
              (with-directory-excursion "apps/desktop"
                (invoke "node_modules/.bin/electron-vite" "build")
                (invoke "node" "scripts/package/package.ts" "--linux" "--x64" "--dir" "--release"))))
          (replace 'install
            (lambda _
              (let ((app (string-append #$output "/lib/pibot"))
                    (bin (string-append #$output "/bin")))
                (copy-recursively "apps/desktop/dist/release/linux-x64/linux-unpacked" app)
                ;; The Guix Node launcher resolves libnode relative to its executable.
                (symlink #$(file-append node-latest "/lib")
                         (string-append app "/resources/lib"))
                (patch-shebang (string-append app "/pi-bot"))
                (mkdir-p bin)
                (let ((launcher (string-append bin "/pibot")))
                  ;; Preserve the library and font environment of Nonguix Electron.
                  (copy-file #$(file-append %electron "/bin/electron") launcher)
                  (substitute* launcher
                    (("^exec -a .*")
                     (string-append "export LD_LIBRARY_PATH="
                                    #$(file-append (lookup-package-input node-latest "libffi") "/lib")
                                    ":$LD_LIBRARY_PATH\n"
                                    "export PATH=" #$(file-append bubblewrap "/bin")
                                    ":" #$(file-append socat "/bin")
                                    ":" #$(file-append which "/bin") ":$PATH\n"
                                    "exec " app "/pi-bot \"$@\"\n"))))
                (let ((desktop (string-append #$output "/share/applications")))
                  (mkdir-p desktop)
                  (call-with-output-file (string-append desktop "/pibot.desktop")
                    (lambda (port)
                      (display "[Desktop Entry]\nType=Application\nName=Pi Bot\nExec=pibot %U\nIcon=pibot\nCategories=Development;\nMimeType=x-scheme-handler/pibot;\n" port))))
                (for-each
                 (lambda (icon)
                   (let ((dir (string-append #$output "/share/icons/hicolor/"
                                             (basename icon ".png") "/apps")))
                     (mkdir-p dir)
                     (copy-file icon (string-append dir "/pibot.png"))))
                 (find-files "apps/desktop/build/icons/linux" "\\.png$")))))
          (delete 'check)
          (add-after 'install 'check-installed
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (let ((report "sandbox-report.txt"))
                  ;; Nested namespaces may be unavailable inside the build daemon.
                  ;; The installed launcher must still print the diagnostic table.
                  (invoke "sh" "-c" "\"$1\" --sandbox-doctor > \"$2\" || test $? = 1"
                          "sh" (string-append #$output "/bin/pibot") report)
                  (invoke "grep" "-Fq" "工具 / Tool" report))))))))
    (home-page "https://github.com/w01fb0ss/PiBot")
    (synopsis "Desktop application for working with teams of AI agents")
    (description "Pi Bot runs named agents locally and supports group chats,
scheduled tasks, browser interaction and tool approvals.")
    (license license:asl2.0)))
