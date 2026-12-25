(define-module (roquix packages pi)
  #:use-module (roquix packages pi-roam-wasm)
  #:use-module ((roquix packages node-wasm) #:select (shiki-oniguruma-wasm))
  #:use-module ((roquix packages node-sources) #:select (pack-npm-archive archive-file))
  #:use-module (roquix packages npm-registry)
  #:use-module (guix build-system cargo)
  #:use-module (gnu packages rust)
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

(define (pi-release-source version hash)
  (origin
    (method url-fetch)
    (uri (string-append "https://github.com/earendil-works/pi/releases/download/v"
                        version "/pi-" version "-source.tar.gz"))
    (sha256 hash)))

(define pi-version "1.6.0")

(define pi-workspaces
  '("telemetry" "schema" "tui" "codemode" "mcp" "ai" "agent" "coding-agent"))

(define pi-source
  (pi-release-source pi-version
                     (base32 "0gj1vkg4kk57h3yhbwi3zza353l1wsnvc2r2kdi17rw4iql9wl8l")))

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

(define remove-unused-pnpm
  #~(lambda _
    ;; The selected workspaces build with tsc and npm.
    (invoke "node" "-e" "
const fs = require('node:fs');
for (const file of ['package.json', 'package-lock.json']) {
  const data = JSON.parse(fs.readFileSync(file, 'utf8'));
  const root = data.packages ? data.packages[''] : data;
  delete root.devDependencies.pnpm;
  if (data.packages) delete data.packages['node_modules/pnpm'];
  fs.writeFileSync(file, JSON.stringify(data, null, 2));
}")))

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
          (add-after 'unpack 'remove-unused-pnpm #$remove-unused-pnpm)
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

(define pi-roam-version "1.11.0")

(define pi-roam-source
  (pi-release-source pi-roam-version
                     (base32 "0x4kw263qvmr9vjaxrk6va8k13xdxjg7679dy8qyd6hwjrx9iwkl")))

(define pi-roam-node
  (package
    (inherit node-latest)
    (version "26.15.1")
    (source
     (origin
       (inherit (package-source node-latest))
       (uri (string-append "https://nodejs.org/dist/v" version "/node-v" version ".tar.xz"))
       (sha256 (base32 "1xz1araz744qnfc5fkvgv9x11fx3c4rb07jl6l1m9dpgzw1n9ifq"))))))

(define pi-env
  (package
    (name "pi-env")
    (version pi-roam-version)
    (source pi-roam-source)
    (build-system cargo-build-system)
    (arguments
     (list #:rust rust-1.95
           #:phases
           #~(modify-phases %standard-phases
               (add-after 'unpack 'enter-daemon
                 (lambda _ (chdir "packages/env/daemon")))
               (add-before 'check 'use-build-shell
                 (lambda _
                   ;; Keep the remote host's /bin/sh fallback in the release binary.
                   (setenv "SHELL" (which "sh"))
                   (substitute* '("src/agent/login_env.rs" "src/sys/unix.rs")
                     (("/bin/sh") (which "sh"))))))))
    (inputs (cargo-inputs 'pi-env #:module '(roquix packages rust-crates)))
    (home-page "https://github.com/earendil-works/pi/tree/main/packages/env")
    (synopsis "Remote execution daemon for Pi")
    (description "This daemon runs commands in remote environments for Pi Durable.")
    (license license:expat)))

(define pi-roam-overrides
  (list
   (cons (npm-archive-url "@earendil-works/pi-images" (package-version pi-images))
         (pack-npm-archive
          #:archive-name (string-append "pi-images-" (package-version pi-images) ".tgz")
          #:directory pi-images
          #:built-files (list (file-append pi-images "/pi-images.wasm"))))
   ;; Durable loads the web bindings with initSync, unlike the Node.js variant.
   (cons (npm-archive-url "@silvia-odwyer/photon" "0.3.3")
         (pack-npm-archive
          #:archive-name "photon-0.3.3.tgz"
          #:directory pi-roam-photon
          #:built-files (list (file-append pi-roam-photon "/photon_rs_bg.wasm"))
          #:files (list (archive-file
                         #:source (plain-file "package.json"
                           "{\"name\":\"@silvia-odwyer/photon\",\"version\":\"0.3.3\",\"type\":\"module\"}")
                         #:destination "package.json"))))))

(define-public pi-roam
  (package
    (name "pi-roam")
    (version pi-roam-version)
    (source pi-roam-source)
    (supported-systems '("x86_64-linux"))
    (build-system node-lock-build-system)
    (native-inputs
     (modify-inputs (node-inputs 'pi-roam #:overrides pi-roam-overrides)
       (prepend node-typescript)))
    (inputs (list pi-roam-node pi-env))
    (arguments
     (list
      #:node pi-roam-node
      #:test-target "check:model-data"
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'remove-unused-pnpm #$remove-unused-pnpm)
          (add-before 'build 'prepare-release
            (lambda _
              ;; The upstream release checks each daemon before and after packing.
              (substitute* "apps/roam/scripts/release-local.ts"
                (("^[[:space:]]*\"(linux-arm64|android-.*|darwin-.*|windows-.*)\",") ""))
              (install-file #$(file-append pi-env "/bin/pi-env")
                            "packages/env/bin/pi-env-linux-x64")
              (copy-file #$(file-append pi-roam-ghostty "/ghostty-vt.wasm")
                         "apps/roam/plugins/terminals/vendor/ghostty/ghostty-vt.wasm")
              ;; Emit with Guix's TypeScript instead of the locked native compiler.
              (delete-file-recursively "node_modules/typescript")
              (symlink #$(file-append node-typescript "/lib/node_modules/typescript")
                       "node_modules/typescript")
              ((@ (guix build json-utils) modify-json) "tsconfig.base.json"
               ((@ (guix build json-utils) add-json-fields) '(("compilerOptions.noCheck" . #t))))))
          (replace 'build
            (lambda _
              (invoke "npm" "run" "release:roam:local" "--"
                      "--out" (string-append (getenv "TMPDIR") "/release")
                      "--skip-test")))
          (replace 'install
            (lambda* (#:key outputs #:allow-other-keys)
              (#$copy-node-runtime
               (string-append (getenv "TMPDIR") "/release/install/node_modules")
               (string-append #$output "/lib/node_modules"))
              (with-directory-excursion "apps/roam"
                ((assoc-ref (@ (guix build node-build-system) %standard-phases)
                            'link-bins)
                 #:outputs outputs))
              (patch-shebang (canonicalize-path (string-append #$output "/bin/pi-roam"))
                             (list #$(file-append pi-roam-node "/bin")))))
          (add-after 'install 'install-shiki-scanner
            (lambda _
              (with-directory-excursion (string-append #$output "/lib")
                ;; Shiki also embeds a copy of its scanner in JavaScript.
                (copy-file #$(file-append shiki-oniguruma-wasm "/onig.wasm")
                           "node_modules/shiki/dist/onig.wasm")
                (invoke "node" "-e"
                        "const fs = require('node:fs');
const js = 'node_modules/@shikijs/engine-oniguruma/dist/wasm-inlined.mjs';
const wasm = fs.readFileSync('node_modules/shiki/dist/onig.wasm');
const source = fs.readFileSync(js, 'utf8');
if (!source.includes('AGFzbQ')) throw Error('missing inline scanner');
fs.writeFileSync(js, source.replace(/AGFzbQ[A-Za-z0-9+/=]+/, wasm.toString('base64')));"))))
          (add-after 'patch-shebangs 'check-installed
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (invoke (string-append #$output "/bin/pi-roam") "paths" "--json")))))))
    (home-page "https://github.com/earendil-works/pi/tree/main/apps/roam")
    (synopsis "Personal Pi server and web interface")
    (description "Pi Roam manages persistent Pi sessions with a separate worker
for each session, a browser interface and a command-line management tool.")
    (license license:expat)))
