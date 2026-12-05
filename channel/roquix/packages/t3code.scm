(define-module (roquix packages t3code)
  #:use-module (roquix build-system node)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module ((guix licenses)
                #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages audio)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages commencement)
  #:use-module (gnu packages chromium)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages cups)
  #:use-module (gnu packages curl)
  #:use-module (gnu packages fontutils)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages gl)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages gnome)
  #:use-module (gnu packages gtk)
  #:use-module (gnu packages imagemagick)
  #:use-module (gnu packages guile)
  #:use-module (gnu packages libffi)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages nss)
  #:use-module (gnu packages ssh)
  #:use-module (gnu packages sqlite)
  #:use-module (gnu packages version-control)
  #:use-module (gnu packages xdisorg)
  #:use-module (gnu packages xorg)
  #:use-module (gnu packages xml)
  #:use-module (srfi srfi-9)
  #:use-module (guix utils)
  #:use-module (guix build-system cargo)
  #:use-module (gnu packages node)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages rust)
  #:use-module (gnu packages zig)
  #:use-module (nongnu packages electron)
  #:use-module (roquix packages node-xyz)
  #:use-module (roquix packages node-wasm)
  #:use-module (roquix packages pdfjs)
  #:use-module ((roquix packages pnpm) #:prefix package:))

(define %t3code-version
  "0.1.13")

(define %t3code-upstream-source
  (origin
    (method url-fetch)
    (uri (string-append
          "https://codeload.github.com/pingdotgg/t3code/tar.gz/refs/tags/v"
          %t3code-version))
    (file-name (string-append "t3code-" %t3code-version ".tar.gz"))
    (sha256 (base32 "158bb8c5mspn2zqyxjx0pxfnrrrawqa7jvngllj49pgrr5bf0kaa"))))

(define %t3code-exclude-proprietary-providers-patch
  (local-file (canonicalize-path (search-path %load-path
                  "roquix/packages/t3code/exclude-proprietary-providers.patch"))))

(define %t3code-disable-agent-feedback-patch
  (local-file (canonicalize-path (search-path %load-path
                  "roquix/packages/t3code/disable-agent-feedback.patch"))))

(define %t3code-source
  (origin
    (inherit %t3code-upstream-source)
    (patches (list %t3code-exclude-proprietary-providers-patch
                   %t3code-disable-agent-feedback-patch))
    (patch-flags #~("-p1" "--fuzz=0"))))

(define electron-for-t3code
  (package
    (inherit electron-41)
    (version "44.10.1")
    (source
     (origin
       (method url-fetch/zipbomb)
       (uri (string-append
             "https://github.com/electron/electron/releases/download/v"
             version "/electron-v" version "-linux-x64.zip"))
       (sha256
        (base32 "0rsimmg9gldafk086ccnbqw4k81md887lmmmwqq1z9qa3fvnis1b"))))))

(define %ghostty-revision
  "3ff6d08fad56f2d6b81420a27bdc56ee707b453e")
(define %ghostty-source
  (origin
    (method url-fetch)
    (uri (string-append
          "https://codeload.github.com/ghostty-org/ghostty/tar.gz/"
          %ghostty-revision))
    (file-name (string-append "ghostty-" %ghostty-revision ".tar.gz"))
    (sha256 (base32 "0r6y8kmkca44h7xln9a4a965bjdg5fvsv6n446h3iihwryz56bam"))))

(define %spdx-licenses
  (origin
    (method url-fetch)
    ;; Match scripts/lib/third-party-licenses.ts, including its cache version.
    (uri
     "https://codeload.github.com/spdx/license-list-data/tar.gz/c4a7237ec8f4654e867546f9f409749300f1bf4c")
    (file-name "spdx-license-list-data-v3.28.0.tar.gz")
    (sha256 (base32 "0cia6f2cadcfx0nmnbr5jb24j0mvd457rfrys1prwhzgik89snpb"))))

(define-record-type <t3code-dependency-reference>
  (make-t3code-dependency-reference source) t3code-dependency-reference?
  (source t3code-dependency-reference-source))

(define (ghostty-dependencies-builder source)
  (with-imported-modules '((guix build utils))
    #~(begin
        (use-modules (guix build utils)
                     (ice-9 ftw)
                     (ice-9 regex)
                     (ice-9 textual-ports)
                     (srfi srfi-1)
                     (srfi srfi-13))
        (define (unpack-source source)
          (mkdir "source")
          (invoke "tar"
                  "xf"
                  source
                  "--strip-components=1"
                  "-C"
                  "source"))
        (define (copy-cache source destination)
          ;; Listing every cache file hides the build output.
          (call-with-output-file "/dev/null"
            (lambda (port)
              (copy-recursively source destination
                                #:log port))))

        (define (dependency-urls file)
          (let ((text (call-with-input-file file
                        get-string-all))
                (pattern (make-regexp "^[ \t]*\\.url = \"([^\"]+)\""
                                      regexp/newline)))
            (let loop ((start 0) (result '()))
              (let ((match (regexp-exec pattern text start)))
                (if match
                    (loop (match:end match)
                          (cons (match:substring match 1) result))
                    result)))))

        (define (fetch-ghostty-dependencies source output zig curl)
          (setenv "HOME"
                  (getcwd))
          (setenv "ZIG_GLOBAL_CACHE_DIR"
                  (string-append (getcwd) "/cache"))
          (unpack-source source)
          ;; Zig 0.15's downloader ignores SSL_CERT_FILE.  curl uses Guix's CA bundle;
          ;; zig fetch computes the same package identity from the local archive.
          ;; https://github.com/ziglang/zig/blob/0.15.2/lib/std/crypto/Certificate/Bundle.zig
          (let ((git-url (make-regexp
                          "^git\\+https://github.com/([^/]+/[^#]+)#([0-9a-f]{40})$"))
                (fetched '()))
            (mkdir "downloads")
            (let loop ()
              (let ((pending
                     (lset-difference
                      string=?
                      (delete-duplicates
                       (append-map dependency-urls
                                   (append
                                    (find-files "source" "build\\.zig\\.zon$")
                                    (if (file-exists? "cache/p")
                                        (find-files "cache/p" "build\\.zig\\.zon$")
                                        '())))
                       string=?)
                      fetched)))
                (unless (null? pending)
                  (for-each (lambda (url)
                              (let* ((match (regexp-exec git-url url))
                                     (download-url (if match
                                                       (string-append
                                                        "https://codeload.github.com/"
                                                        (match:substring match 1)
                                                        "/tar.gz/"
                                                        (match:substring match 2))
                                                       url))
                                     (archive (string-append (getcwd)
                                                             "/downloads/"
                                                             (number->string (length
                                                                              fetched))
                                                             "-"
                                                             (if match
                                                                 "source.tar.gz"
                                                                 (basename url)))))
                                (invoke curl
                                        "-fL"
                                        "--retry"
                                        "3"
                                        download-url
                                        "-o"
                                        archive)
                                (invoke zig "fetch" archive)
                                (set! fetched
                                      (cons url fetched))))
                            pending)
                  (loop)))))
          (copy-cache "cache/p" output))

        (setenv "PATH"
                (string-append #+tar "/bin:"
                               #+gzip "/bin"))
        (setenv "SSL_CERT_FILE"
                #+(file-append nss-certs-for-test
                               "/etc/ssl/certs/ca-certificates.crt"))
        (fetch-ghostty-dependencies #+source
                                    #$output
                                    #+(file-append zig-0.15 "/bin/zig")
                                    #+(file-append curl "/bin/curl")))))

(define* (ghostty-dependencies-fetch ref hash-algo hash
                                    #:optional name
                                    #:key (system (%current-system))
                                    #:allow-other-keys)
  (let ((source (t3code-dependency-reference-source ref)))
    (gexp->derivation (or name "t3code-ghostty-dependencies")
                      (ghostty-dependencies-builder source)
                      #:system system
                      #:hash-algo hash-algo
                      #:hash hash
                      #:recursive? #t
                      #:local-build? #t
                      #:leaked-env-vars '("http_proxy" "https_proxy"
                                          "HTTP_PROXY" "HTTPS_PROXY"
                                          "no_proxy" "NO_PROXY"))))

(define %ghostty-dependencies
  (origin
    (method ghostty-dependencies-fetch)
    (uri (make-t3code-dependency-reference %ghostty-source))
    (file-name "t3code-ghostty-dependencies")
    (sha256 (base32 "1dijcqj9cw582pya9lrksaa7afw6q7gq3jfb5cq28br5ja2kwwry"))))

(define* (t3code-native-helper name directory #:key (native-inputs '()))
  (package
    (name name)
    (version %t3code-version)
    (source
     %t3code-upstream-source)
    (build-system cargo-build-system)
    (arguments
     (list
      #:rust rust-1.95
      #:install-source? #f
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'enter-helper
            (lambda _
              (chdir #$(string-append "native/" directory)))))))
    (native-inputs native-inputs)
    (inputs (cargo-inputs (string->symbol name)
                          #:module '(roquix packages rust-crates)))
    (home-page "https://github.com/pingdotgg/t3code")
    (synopsis "Native helper for T3 Code")
    (description "This package builds a T3 Code native helper from source.")
    (license license:expat)))

(define t3-resource-monitor
  (t3code-native-helper "t3-resource-monitor" "resource-monitor"))
(define t3-hyprland-snap-shot
  (t3code-native-helper "t3-hyprland-snap-shot" "hyprland-snap-shot"))
(define t3-kde-snap-shot
  (t3code-native-helper "t3-kde-snap-shot" "kde-snap-shot"
                      #:native-inputs (list dbus)))

(define %t3code-dependency-selector
  (local-file (canonicalize-path (search-path %load-path
                  "roquix/packages/t3code/select-runtime-roots.mjs"))))

(define %t3code-installed-tests
  (local-file (canonicalize-path (dirname (search-path %load-path
                  "roquix/packages/t3code/package-tests/check-installed")))
              #:recursive? #t))

(define* (t3code-build-phases version ghostty-revision dependency-selector
                              #:key (desktop? #t))
  (with-extensions (list guile-json-4)
    #~(let ()
        (define (command-output . arguments)
          (let* ((port (apply open-pipe* OPEN_READ arguments))
                 (text (get-string-all port))
                 (status (close-pipe port)))
            (unless (zero? status)
              (error "command failed" arguments status))
            (string-trim-right text)))

        (define (patch-native-files directory inputs)
          ;; Build tools have library directories too.  Adding them here would retain
          ;; the Zig/LLVM toolchain in the installed application's closure.
          (let* ((runtime-inputs (filter-map (lambda (name)
                                               (assoc-ref inputs name))
                                             '("libc" "gcc-toolchain" "gcc:lib"
                                               "zlib"
                                               "gtk+"
                                               "glib"
                                               "nspr"
                                               "nss"
                                               "dbus"
                                               "dbus-glib"
                                               "at-spi2-core"
                                               "cups"
                                               "cairo"
                                               "pango"
                                               "gdk-pixbuf"
                                               "libdbusmenu"
                                               "libappindicator"
                                               "libx11"
                                               "libxcomposite"
                                               "libxdamage"
                                               "libxext"
                                               "libxfixes"
                                               "libxrandr"
                                               "mesa"
                                               "expat"
                                               "libxcb"
                                               "libxkbcommon"
                                               "eudev"
                                               "alsa-lib"
                                               "libsecret")))
                 (libraries (append (search-path-as-list '("lib") runtime-inputs)
                                    (if (assoc-ref inputs "nss")
                                        (list (string-append (assoc-ref inputs "nss")
                                                             "/lib/nss"))
                                        '())))
                 (interpreter (search-input-file inputs
                                                 "/lib/ld-linux-x86-64.so.2")))
            (for-each (lambda (file)
                        (let ((elf (call-with-input-file file
                                     (lambda (port)
                                       (parse-elf (get-bytevector-all port))))))
                          (when (any (lambda (segment)
                                       (= PT_DYNAMIC
                                          (elf-segment-type segment)))
                                     (elf-segments elf))
                            (when (any (lambda (segment)
                                         (= PT_INTERP
                                            (elf-segment-type segment)))
                                       (elf-segments elf))
                              (invoke "patchelf" "--set-interpreter" interpreter
                                      file))
                            ;; The upstream native dependencies can dlopen siblings via $ORIGIN.
                            (invoke "patchelf" "--set-rpath"
                                    (string-join (cons (command-output
                                                        "patchelf"
                                                        "--print-rpath" file)
                                                       libraries) ":") file))))
                      ;; Directory symlinks in node_modules also reach this scan.
                      ;; elf-file? reads their contents and catches EISDIR, leaving
                      ;; ports for GC; repeated probes can exhaust file descriptors.
                      ;; Restrict probes to regular files so they close normally.
                      (filter (lambda (file)
                                (and (eq? 'regular (stat:type (stat file)))
                                     (elf-file? file)))
                              (find-files directory ".*")))))

        (define* (configure-application #:key inputs #:allow-other-keys)
          (setenv "HOME"
                  (string-append (getcwd) "/.home"))
          (mkdir-p (getenv "HOME"))
          (setenv "PATH"
                  (string-append (getcwd) "/node_modules/.bin:"
                                 (getenv "PATH")))
          ;; Some optional platform packages in the lock contain unused binaries.
          (let ((built? #$(node-built-file? 't3code)))
            (for-each delete-file
                      (find-files "node_modules"
                                  (lambda (file stat)
                                    (and (eq? 'regular (stat:type stat))
                                         (elf-file? file) (not (built? file)))))))
          ;; Vitest imports the ESM lexer while loading the web build config.
          ;; The sanitized archive retains its synchronous JavaScript backend.
          (for-each
           (lambda (backend)
             (let ((entry (string-append (dirname backend) "/lexer.js")))
               (unless (file-exists? entry)
                 (call-with-output-file entry
                   (lambda (port)
                     (display "export { parse } from './lexer.asm.js';\n" port)
                     (display "export const init = Promise.resolve();\n" port)
                     (display "export function initSync() {}\n" port))))))
           (find-files "node_modules/.pnpm" "^lexer\\.asm\\.js$"))
          (patch-native-files "node_modules" inputs)
          (mkdir "spdx")
          (invoke "tar"
                  "xf"
                  (assoc-ref inputs "spdx-licenses")
                  "--strip-components=1"
                  "-C"
                  "spdx")
          (copy-recursively "spdx/json/details"
                            ".generated/third-party-licenses/spdx/v3.28.0")
          (mkdir "ghostty")
          (invoke "tar"
                  "xf"
                  (assoc-ref inputs "ghostty-source")
                  "--strip-components=1"
                  "-C"
                  "ghostty")
          (setenv "ZIG_GLOBAL_CACHE_DIR"
                  (string-append (getcwd) "/zig-cache"))
          (copy-recursively (assoc-ref inputs "ghostty-dependencies")
                            "zig-cache/p")
          (invoke "chmod" "-R" "u+w" "zig-cache"))

        (define (build-application inputs version ghostty-revision)
          (setenv "APP_VERSION" version)
          ;; The release tag is newer than the workspace manifests.  The web and
          ;; backend must report the version selected by the Guix package as well.
          (substitute* '("package.json" "apps/web/package.json"
                         "apps/server/package.json" "apps/desktop/package.json")
            (("\"version\": \"[^\"]+\"")
             (string-append "\"version\": \"" version "\"")))
          (with-directory-excursion "ghostty"
            (invoke "zig"
                    "build"
                    "-Demit-lib-vt"
                    "-Dtarget=wasm32-freestanding"
                    "-Doptimize=ReleaseSmall"
                    "-Dstrip=true"
                    (string-append "-Dlib-version-string=0.1.0-dev+"
                                   ghostty-revision)))
          (copy-file "ghostty/zig-out/bin/ghostty-vt.wasm"
                     "apps/web/src/terminal/ghostty/vendor/ghostty-vt.wasm")
          (invoke "zig"
           "build-exe"
           "apps/web/scripts/ghostty-write-pty.zig"
           "-target"
           "wasm32-freestanding"
           "-O"
           "ReleaseSmall"
           "-fno-entry"
           "-rdynamic"
           "-femit-bin=apps/web/src/terminal/ghostty/vendor/ghostty-write-pty.wasm")
          ;; Node-API keeps the source-built terminal addon usable by both runtimes.
          ;; Compile the terminal addon instead of using its platform prebuild.
          (with-directory-excursion "apps/server/node_modules/node-pty"
            (delete-file-recursively "prebuilds")
            (mkdir-p "build/Release")
            (invoke "g++"
                    "-std=c++17"
                    "-shared"
                    "-fPIC"
                    "-O2"
                    "-pthread"
                    "-DNAPI_CPP_EXCEPTIONS"
                    (string-append "-I"
                                   (assoc-ref inputs "node") "/include/node")
                    (string-append "-I"
                                   (canonicalize-path "../node-addon-api"))
                    "src/unix/pty.cc"
                    "-o"
                    "build/Release/pty.node"
                    "-lutil"))
          (with-directory-excursion "apps/web"
            (invoke "vp" "build"))
          (with-directory-excursion "apps/server"
            (invoke "vp" "pack"))
          (copy-recursively "apps/web/dist" "apps/server/dist/client")
          (when #$desktop?
            (with-directory-excursion "apps/desktop"
              (invoke "node" "scripts/build-browser-secret.mjs")
              (invoke "node" "scripts/build-preview-annotation-css.mjs")
              (invoke "vp" "pack"))
            ;; Electron uses the full-size PNG; hicolor needs nominal sizes.
            ;; https://specifications.freedesktop.org/icon-theme/0.12/
            (let* ((source (if (string-match "-nightly\\.[0-9]{8}\\.[0-9]+$" version)
                               "assets/nightly/nightly-universal-1024.png"
                               "assets/prod/black-universal-1024.png"))
                   (resources "apps/desktop/resources")
                   (icons (string-append resources "/icons")))
              (mkdir-p icons)
              (copy-file source (string-append resources "/icon.png"))
              (for-each
               (lambda (size)
                 (let ((dimensions (format #f "~ax~a" size size)))
                   (invoke (search-input-file inputs "/bin/convert")
                           source "-resize" dimensions
                           (string-append icons "/" dimensions ".png"))))
               '(16 22 24 32 48 64 128 256 512)))))

        (define* (check-application #:key tests? inputs #:allow-other-keys)
          (when tests?
            ;; These upstream suites cover the bundle boundary and staged resources.
            ;; GUI/provider suites require a running session or credentials.
            (with-directory-excursion "scripts"
              (invoke "vp" "test" "--config" "../vite.config.ts"
                      "lib/cli-external-packages.test.ts"))
            (with-directory-excursion "apps/web"
              (invoke "vp" "test" "src/terminal/ghostty/runtimeAbi.test.ts"))
            (when #$desktop?
              (with-directory-excursion "apps/desktop"
                ;; Vitest's global setup checks and chmods the Electron runtime.
                (copy-recursively (string-append (assoc-ref inputs "electron")
                                                 "/share/electron")
                                  "node_modules/electron/dist")
                (invoke "vp" "test" "scripts/browser-secret-native.test.mjs"
                        "src/app/DesktopEnvironment.test.ts")))))

        (define (install-application inputs output version
                                     dependency-selector)
          (let* ((appdir (string-append output "/lib/t3code"))
                 (resources (string-append appdir "/resources"))
                 (application (string-append resources "/app"))
                 (runtime (string-append (assoc-ref inputs
                                                    "electron")
                                         "/share/electron"))
                 (bin (string-append output "/bin")))
            (mkdir-p appdir)
            ;; A private resources directory preserves app.isPackaged and helper lookup.
            (for-each (lambda (file)
                        (unless (member file
                                        '("." ".." "resources"))
                          (copy-recursively (string-append
                                             runtime "/" file)
                                            (string-append
                                             appdir "/" file))))
                      (scandir runtime))
            (rename-file (string-append appdir "/electron")
                         (string-append appdir "/t3code"))
            (chmod (string-append appdir "/t3code") #o755)
            (mkdir-p resources)
            (stage-runtime-dependencies (getcwd) application dependency-selector)
            (for-each (lambda (directory)
                        (copy-recursively directory
                                          (string-append
                                           application "/"
                                           directory)))
                      '("apps/server/dist"
                        "apps/desktop/dist-electron"))
            (call-with-output-file (string-append application
                                    "/package.json")
              (lambda (port)
                (scm->json (list (cons "name" "t3code")
                                (cons "version" version)
                                (cons "private" #t)
                                (cons "main" "apps/desktop/dist-electron/boot.cjs"))
                           port)))
            (install-file "LICENSE" application)
            ;; GNOME installs this bundle on demand; omitting it breaks screen capture.
            (let* ((extension "apps/desktop/gnome-extension")
                   (manifest (call-with-input-file (string-append
                                                    extension
                                                    "/bundle.json")
                               json->scm)))
              (for-each (lambda (file)
                          (let ((target (string-append
                                         resources
                                         "/gnome-extension/"
                                         file)))
                            (mkdir-p (dirname target))
                            (copy-file (string-append extension
                                        "/" file) target)))
                        (vector->list (assoc-ref manifest
                                                 "files"))))
            (for-each (lambda (helper)
                        (let ((directory (car helper))
                              (name (cdr helper)))
                          (install-file (search-input-file
                                         inputs
                                         (string-append "/bin/"
                                          name))
                                        (string-append
                                         resources "/"
                                         directory))))
                      '(("resource-monitor" . "t3-resource-monitor")
                        ("hyprland-capture" . "t3-hyprland-snap-shot")
                        ("kde-capture" . "t3-kde-snap-shot")))
            (install-file
             "native/browser-secret/build/x64/t3-browser-secret"
             (string-append resources "/browser-secret"))
            ;; Pre-ready desktop registration reads this app-relative icon before
            ;; the resource resolver is available.
            ;; https://github.com/pingdotgg/t3code/blob/v0.0.44/apps/desktop/src/app/DesktopPreReadyPlatform.ts
            (for-each (lambda (target)
                        (mkdir-p (dirname target))
                        (copy-file "apps/desktop/resources/icon.png"
                                   target))
                      (list (string-append resources "/icon.png")
                            (string-append application
                             "/apps/desktop/prod-resources/icon.png")))
            ;; Upstream's nominal sizes are indexed by hicolor; the original
            ;; 1024-pixel resource alone is not discoverable by named lookup.
            ;; https://specifications.freedesktop.org/icon-theme/0.12/
            (for-each
             (lambda (image)
               (let ((icon (string-append output "/share/icons/hicolor/"
                                         (basename image ".png")
                                         "/apps/t3code.png")))
                 (mkdir-p (dirname icon))
                 (copy-file image icon)))
             (find-files "apps/desktop/resources/icons" "\\.png$"))
            (install-file "LICENSE"
                          (string-append output
                           "/share/licenses/t3code"))
            (invoke "chmod" "-R" "u+w" appdir)
            (patch-native-files appdir inputs)
            (mkdir-p bin)
            (call-with-output-file (string-append appdir
                                                  "/AppRun")
              (lambda (port)
                (format port
                 "#!~a~%if unshare -Ur true 2>/dev/null; then~%  exec ~s \"$@\"~%else~%  exec ~s --no-sandbox \"$@\"~%fi~%"
                 (search-input-file inputs "/bin/sh")
                 (string-append appdir "/t3code")
                 (string-append appdir "/t3code"))))
            (chmod (string-append appdir "/AppRun") #o755)
            ;; Bash initializes an unexported SHELL from passwd.  Only
            ;; an exported value represents the caller's chosen shell.
            (call-with-output-file (string-append bin "/t3code")
              (lambda (port)
                (format port
                 "#!~a~%case \"$(export -p)\" in~%  *\"declare -x SHELL=\"*|*\"export SHELL=\"*) ;;~%  *) unset SHELL ;;~%esac~%export SHELL=\"${SHELL:-~a}\"~%exec ~s \"$@\"~%"
                 (search-input-file inputs "/bin/sh")
                 (search-input-file inputs "/bin/bash")
                 (string-append appdir "/AppRun"))))
            (chmod (string-append bin "/t3code") #o755)
            (mkdir-p (string-append output
                                    "/share/applications"))
            ;; Upstream writes a hidden URL handler under its desktop identity.
            ;; A distinct menu launcher avoids its user-level NoDisplay override.
            ;; https://github.com/pingdotgg/t3code/blob/v0.0.44/apps/desktop/src/app/DesktopLinuxUrlHandler.ts
            (for-each
             (lambda (entry)
               (call-with-output-file
                   (string-append output "/share/applications/" (car entry))
                 (lambda (port)
                   (format port
                    "[Desktop Entry]~%Type=Application~%Name=T3 Code~%Exec=~a/bin/t3code %U~%Icon=t3code~%MimeType=x-scheme-handler/t3code;~%~a"
                    output (cdr entry)))))
             '(("t3code.desktop" . "Categories=Development;\nStartupWMClass=t3code\n")
               ("com.t3tools.T3Code.desktop" . "NoDisplay=true\n")))))

        (define (install-cli inputs output dependency-selector)
          (let* ((application (string-append output "/lib/t3code-cli"))
                 (bin (string-append output "/bin")))
            (stage-runtime-dependencies (getcwd) application dependency-selector
                                        #:variant "cli")
            (copy-recursively "apps/server/dist"
                              (string-append application "/apps/server/dist"))
            (copy-file "apps/server/package.json"
                       (string-append application "/apps/server/package.json"))
            (install-file "LICENSE"
                          (string-append output "/share/licenses/t3code-cli"))
            (patch-native-files application inputs)
            (mkdir-p bin)
            (call-with-output-file (string-append bin "/t3")
              (lambda (port)
                (format port
                 "#!~a~%case \"$(export -p)\" in~%  *\"declare -x SHELL=\"*|*\"export SHELL=\"*) ;;~%  *) unset SHELL ;;~%esac~%export SHELL=\"${SHELL:-~a}\"~%exec ~s ~s \"$@\"~%"
                 (search-input-file inputs "/bin/sh")
                 (search-input-file inputs "/bin/bash")
                 (search-input-file inputs "/bin/node")
                 (string-append application "/apps/server/dist/bin.mjs"))))
            (chmod (string-append bin "/t3") #o755)
            (wrap-program (string-append bin "/t3")
              ;; Both launchers disable T3 Code telemetry and the OpenTelemetry
              ;; SDK so that even a configured exporter cannot send data.
              '("T3CODE_TELEMETRY_ENABLED" ":" = ("false"))
              '("T3CODE_OTEL_SDK_DISABLED" ":" = ("true"))
              `("PATH" ":" prefix
                ,(map (lambda (file)
                        (dirname (search-input-file inputs file)))
                      '("/bin/bash" "/bin/env" "/bin/git" "/bin/ssh"))))))

        (define* (wrap-desktop #:key inputs outputs #:allow-other-keys)
          (let ((gtk (assoc-ref inputs "gtk+"))
                (fontconfig-file
                 (search-input-file inputs "/etc/fonts/fonts.conf")))
            (wrap-program (string-append (assoc-ref outputs "out") "/bin/t3code")
              '("T3CODE_TELEMETRY_ENABLED" ":" = ("false"))
              '("T3CODE_OTEL_SDK_DISABLED" ":" = ("true"))
              `("PATH" ":" prefix
                ,(map (lambda (file)
                        (dirname (search-input-file inputs file)))
                      '("/bin/bash" "/bin/true"
                        "/bin/unshare"
                        "/bin/git"
                        "/bin/ssh"
                        "/bin/xdg-open"
                        "/bin/update-desktop-database")))
              `("FONTCONFIG_FILE" ":" =
                (,fontconfig-file))
              ;; The configuration includes conf.d relative to Fontconfig's
              ;; search directory, which Electron cannot infer from Guix paths.
              ;; https://fontconfig.pages.freedesktop.org/fontconfig/fontconfig-user.html
              `("FONTCONFIG_PATH" ":" =
                (,(dirname fontconfig-file)))
              `("GDK_PIXBUF_MODULE_FILE" ":" =
                (,(string-append gtk "/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache")))
              `("GSETTINGS_SCHEMA_DIR" ":" =
                (,(string-append gtk "/share/glib-2.0/schemas")))
              `("XDG_DATA_DIRS" ":" prefix
                (,(string-append (assoc-ref inputs "shared-mime-info") "/share")))
              `("LD_LIBRARY_PATH" ":" prefix
                (,(string-append (assoc-ref inputs "nss") "/lib/nss") ,(string-append
                                                                        (assoc-ref
                                                                         inputs
                                                                         "libappindicator")
                                                                        "/lib")))
              '("T3CODE_DISABLE_AUTO_UPDATE" ":" =
                ("true")))))

        (modify-phases %standard-phases
          (add-after 'validate-runpath 'check-source-built-wasm
            (lambda* (#:key tests? outputs #:allow-other-keys)
              (when tests?
                (invoke "node"
                        #$(file-append %t3code-installed-tests "/check-wasm.mjs")
                        (assoc-ref outputs "out")
                        #$betteroffice-wasm
                        #$playwright-webp-wasm
                        #$sql-js-wasm
                        #$pdfjs-wasm
                        "apps/web/src/terminal/ghostty/vendor"))))
          (add-after 'validate-runpath 'check-proprietary-provider-exclusion
            (lambda* (#:key tests? outputs #:allow-other-keys)
              (when tests?
                (invoke "node"
                        #$(file-append %t3code-installed-tests
                                       "/check-proprietary-provider-exclusion.mjs")
                        (assoc-ref outputs "out")))))
          (add-after 'validate-runpath 'check-installed
            (lambda* (#:key tests? inputs outputs #:allow-other-keys)
              (when tests?
                (if #$desktop?
                    (invoke "env"
                            (string-append "GUILE_LOAD_PATH="
                                           (string-join %load-path ":"))
                            (string-append "GUILE_LOAD_COMPILED_PATH="
                                           (string-join %load-compiled-path ":"))
                            #+(file-append guile-3.0 "/bin/guile")
                        "--no-auto-compile"
                        #$(file-append %t3code-installed-tests "/check-installed")
                        (assoc-ref outputs "out")
                        (search-input-file inputs "/lib/libgio-2.0.so")
                        (search-input-file inputs "/lib/libgtk-3.so")
                        (dirname (dirname (search-input-file inputs
                                            "/share/icons/hicolor/index.theme"))))
                    (invoke "node"
                            #$(file-append %t3code-installed-tests "/check-cli-installed.mjs")
                            (assoc-ref outputs "out")
                            #$(file-append %t3code-installed-tests "/native-modules.mjs")
                            #$version)))))
          (add-after 'unpack 'use-guix-preview-browser
            (lambda* (#:key inputs #:allow-other-keys)
              ;; The downloaded Chrome for Testing assumes an FHS loader.  Both
              ;; preview tabs and HTML rendering share this service layer.
              ;; https://github.com/pingdotgg/t3code/blob/v0.1.0/apps/server/src/preview/PreviewBrowser.ts
              (let ((chromium (search-input-file inputs "/bin/chromium")))
                (substitute* "apps/server/src/preview/PreviewBrowser.ts"
                  (("return yield\\* makePreviewBrowser\\(\\{ baseDir: config.baseDir \\}\\);")
                   (format #f
                           (string-append
                            "return PreviewBrowser.of({~%"
                            "      executable: Effect.succeed(~s),~%"
                            "      installed: Effect.succeed(Option.some(~s)),~%"
                            "    });")
                           chromium chromium))))))
          (delete 'bootstrap)
          (add-after 'install-node-inputs 'configure-application
            configure-application)
          (add-after 'configure-application 'use-toolchain-vite
            (lambda _
              ;; Vitest's auto-installed peer bypasses the workspace's Vite alias.
              ;; Loading its config must use the same source-built toolchain as
              ;; the application, including Vite Plus's embedded Rolldown.
              (let ((vite (canonicalize-path "apps/web/node_modules/vite")))
                (for-each
                 (lambda (entry)
                   (let ((peer (string-append "node_modules/.pnpm/" entry
                                              "/node_modules/vite")))
                     (when (and (file-exists? peer)
                                (eq? 'symlink (stat:type (lstat peer))))
                       (delete-file peer)
                       (symlink vite peer))))
                 (scandir "node_modules/.pnpm")))))
          (replace 'build
            (lambda* (#:key inputs #:allow-other-keys)
              (build-application inputs
                                 #$version
                                 #$ghostty-revision)))
          (replace 'check
            check-application)
          (replace 'install
            (lambda* (#:key inputs outputs #:allow-other-keys)
              (if #$desktop?
                  (install-application inputs
                                       (assoc-ref outputs "out")
                                       #$version
                                       #$dependency-selector)
                  (install-cli inputs (assoc-ref outputs "out")
                               #$dependency-selector))))
          (add-after 'install 'wrap-desktop
            (lambda* (#:key inputs outputs #:allow-other-keys)
              (when #$desktop?
                (wrap-desktop #:inputs inputs #:outputs outputs))))))))

(define-public t3code
  (package
    (name "t3code")
    (version %t3code-version)
    (source
     %t3code-source)
    (build-system node-lock-build-system)
    (arguments
     (list
      #:node node
      #:modules '((roquix build node-lock-build-system)
                  (guix build utils)
                  (roquix build t3code staging)
                  (guix elf)
                  (json)
                  (ice-9 ftw)
                  (ice-9 popen)
                  (ice-9 regex)
                  (rnrs io ports)
                  (srfi srfi-1)
                  (srfi srfi-13))
      #:imported-modules `(,@%node-lock-build-system-modules
                           (guix build syscalls)
                           (roquix build t3code staging)
                           (guix elf))
      #:phases (t3code-build-phases version %ghostty-revision
                                    %t3code-dependency-selector)))
    (native-inputs `(("xvfb-run" ,xvfb-run)
                     ("hicolor-icon-theme" ,hicolor-icon-theme)
                     ("imagemagick" ,imagemagick)
                     ("pkg-config" ,pkg-config)
                     ("patchelf" ,patchelf)
                     ("zig" ,zig-0.15)
                     ,@(node-inputs 't3code
                                    #:workspaces '("@t3tools/desktop..." "t3..."
                                                   "@t3tools/scripts..." "@t3tools/monorepo"))
                     ("pnpm" ,package:pnpm)
                     ("ghostty-source" ,%ghostty-source)
                     ("ghostty-dependencies" ,%ghostty-dependencies)
                     ("spdx-licenses" ,%spdx-licenses)))
    ;; Playwright ships a Node CLI whose installed shebang must remain usable.
    (inputs (list node
                  ungoogled-chromium
                  electron-for-t3code
                  t3-resource-monitor
                  t3-hyprland-snap-shot
                  t3-kde-snap-shot
                  bash-minimal
                  coreutils-minimal
                  util-linux
                  git-minimal
                  openssh
                  xdg-utils
                  desktop-file-utils
                  fontconfig
                  shared-mime-info
                  gcc-toolchain
                  zlib
                  gtk+
                  glib
                  nspr
                  nss
                  dbus
                  dbus-glib
                  at-spi2-core
                  cups
                  cairo
                  pango
                  gdk-pixbuf
                  libdbusmenu
                  libappindicator
                  libx11
                  libxcomposite
                  libxdamage
                  libxext
                  libxfixes
                  libxrandr
                  mesa
                  expat
                  libxcb
                  libxkbcommon
                  eudev
                  alsa-lib
                  libsecret))
    (supported-systems '("x86_64-linux"))
    (home-page "https://t3.codes")
    (synopsis "Desktop control surface for coding agents")
    (description
     "T3 Code is a desktop interface for local coding agents.  It provides
conversation management, a terminal, Git integration, and remote connections.
Install the provider command-line tools separately to use their subscriptions.
This package builds the application, terminal WASM, native helpers, and runtime
addons from source, including the native build tools.  It uses the upstream
Electron runtime.")
    (license license:expat)))

(define-public t3code-cli
  (package
    (inherit t3code)
    (name "t3code-cli")
    (arguments
     (substitute-keyword-arguments (package-arguments t3code)
       ((#:phases phases)
        (t3code-build-phases %t3code-version %ghostty-revision
                             %t3code-dependency-selector
                             #:desktop? #f))))
    (inputs (list (list "node" node)
                  (list "ungoogled-chromium" ungoogled-chromium)
                  (list "bash-minimal" bash-minimal)
                  (list "coreutils-minimal" coreutils-minimal)
                  (list "git-minimal" git-minimal)
                  (list "openssh" openssh)
                  (list "gcc:lib" gcc "lib")))
    (synopsis "Web interface and command-line server for coding agents")
    (description
     "T3 Code provides a Web interface, terminal, Git integration, and remote
connections for local coding agents.  The t3 command starts the server and
manages pairing and client authentication.  Install the provider command-line
tools separately to use their subscriptions.  This package builds the server,
Web interface, terminal WASM, and native addons from source and runs on Node.js.")
    (license license:expat)))

;; Pin feat/opencode-session-sharing so branch updates cannot change the build.
(define %t3code-rocktakey-commit
  "96dbb83e43f634fc2998b5eb071f4d761dfc0265")

(define %t3code-rocktakey-version
  (git-version %t3code-version "0" %t3code-rocktakey-commit))

(define %t3code-rocktakey-source
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/ROCKTAKEY/t3code/tar.gz/"
          %t3code-rocktakey-commit))
    (file-name (string-append "t3code-rocktakey-" %t3code-rocktakey-version
                              ".tar.gz"))
    (sha256 (base32 "1v7bnzcma6lw7nagr9vhwpg9n8c4hbkmfx1a8cyqjwfc7696mkny"))
    (patches (list %t3code-exclude-proprietary-providers-patch
                   %t3code-disable-agent-feedback-patch))
    (patch-flags #~("-p1" "--fuzz=0"))))

(define* (t3code-rocktakey-package base
                                   #:key (desktop? #t))
  (package
    (inherit base)
    (name (string-append (package-name base) "-rocktakey"))
    (version %t3code-rocktakey-version)
    (source
     %t3code-rocktakey-source)
    (arguments
     (substitute-keyword-arguments (package-arguments base)
       ((#:phases phases)
        (t3code-build-phases version %ghostty-revision
                             %t3code-dependency-selector
                             #:desktop? desktop?))))
    (home-page "https://github.com/ROCKTAKEY/t3code")
    (synopsis (if desktop?
               "Desktop coding agents with Codex and OpenCode session sharing"
               "Web coding agents with Codex and OpenCode session sharing"))
    (description (string-append (package-description base)
                  "  This variant includes Codex and OpenCode session sharing
from the feat/opencode-session-sharing branch of ROCKTAKEY's fork."))))

(define-public t3code-rocktakey
  (t3code-rocktakey-package t3code))

(define-public t3code-cli-rocktakey
  (t3code-rocktakey-package t3code-cli
                            #:desktop? #f))
