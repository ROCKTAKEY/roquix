(define-module (roquix packages mattermost)
  #:use-module (roquix build-system node)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module ((guix licenses)
                #:prefix license:)
  #:use-module (guix download)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages base)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages gnome)
  #:use-module (gnu packages pulseaudio)
  #:use-module (gnu packages node)
  #:use-module (nongnu packages electron))

(define %mattermost-version
  "6.4.2")

(define %mattermost-source
  (origin
    (method url-fetch)
    (uri (string-append
          "https://codeload.github.com/mattermost/desktop/tar.gz/refs/tags/v"
          %mattermost-version))
    (file-name (string-append "mattermost-desktop-" %mattermost-version
                              ".tar.gz"))
    (sha256 (base32 "1hpa2hzd17m37aa41apg8xhp3pixsxbqs69icj9rj9fs6shkxl90"))))

(define electron-for-mattermost
  (package
    (inherit electron-41)
    (version "45.2.1")
    (source
     (origin
       (method url-fetch/zipbomb)
       (uri (string-append
             "https://github.com/electron/electron/releases/download/v"
             version "/electron-v" version "-linux-x64.zip"))
       (sha256
        (base32 "1swv97x3sm6gkg8ak3bhs5xhw0z7fd77gs7hyfjg2jkqwhdgqvk1"))))))

(define-public mattermost-desktop
  (package
    (name "mattermost-desktop")
    (version %mattermost-version)
    (source
     %mattermost-source)
    (build-system node-lock-build-system)
    (arguments
     (list
      #:node node
      #:modules '((roquix build node-lock-build-system)
                  (guix build utils)
                  (ice-9 ftw)
                  (ice-9 regex))
      #:phases
      #~(modify-phases %standard-phases
          (replace 'validate-runpath
            (lambda* (#:key outputs validate-runpath? #:allow-other-keys)
              ;; Nonguix resolves Electron's libraries through its launcher.
              ;; Check the native code compiled by this package independently.
              ((assoc-ref %standard-phases
                          'validate-runpath)
               #:outputs outputs
               #:validate-runpath? validate-runpath?
               #:elf-directories
               '("lib/mattermost-desktop/resources/app/node_modules/koffi"))))
          (add-after 'install-node-inputs 'prepare-dependencies
            (lambda* (#:key inputs #:allow-other-keys)
              (setenv "HOME"
                      (string-append (getcwd) "/home"))
              (mkdir-p (getenv "HOME"))
              (setenv "ELECTRON_SKIP_BINARY_DOWNLOAD" "1")
              (setenv "ELECTRON_OVERRIDE_DIST_PATH"
                      (string-append (assoc-ref inputs "electron") "/bin"))
              (setenv "PATH"
                      (string-append (getcwd) "/node_modules/.bin:"
                                     (getenv "PATH")))
              (invoke "node" "node_modules/patch-package/index.js")
              ;; Release archives have no Git metadata.  Upstream release builds
              ;; suppress the development revision in the displayed version.
              (substitute* "webpack.config.base.js"
                (("const VERSION = .*;")
                 "const VERSION = '';"))
              (setenv "GITHUB_WORKFLOW" "release")))
          (replace 'build
            (lambda _
              (invoke "npm" "run" "build-prod")))
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (invoke "npm" "run" "check-types")
                (invoke "node" "node_modules/jest/bin/jest.js" "--runInBand"))))
          (replace 'install
            (lambda* (#:key inputs outputs #:allow-other-keys)
              (let* ((out (assoc-ref outputs "out"))
                     (appdir (string-append out "/lib/mattermost-desktop"))
                     (application (string-append appdir "/resources/app"))
                     (runtime (string-append (assoc-ref inputs "electron")
                                             "/share/electron")))
                (mkdir-p appdir)
                ;; A private resources directory keeps Electron's app.isPackaged
                ;; and process.resourcesPath consistent with upstream releases.
                (for-each (lambda (file)
                            (unless (member file
                                            '("." ".." "resources"))
                              (copy-recursively (string-append runtime "/"
                                                               file)
                                                (string-append appdir "/" file))))
                          (scandir runtime))
                (rename-file (string-append appdir "/electron")
                             (string-append appdir "/mattermost-desktop"))
                (copy-recursively "dist" application)
                (copy-file "package.json"
                           (string-append application "/package.json"))
                (substitute* (string-append application "/package.json")
                  (("dist/index.js")
                   "index.js"))
                (copy-recursively "node_modules/koffi" (string-append application "/node_modules/koffi"))
                ;; These imports are external to webpack even on Linux.  Their
                ;; JavaScript guards defer the platform-specific native loads.
                ;; https://github.com/mattermost/desktop/blob/v6.4.2/webpack.config.main.js
                (for-each (lambda (name)
                            (let ((destination
                                   (string-append application "/node_modules/" name)))
                              (copy-recursively (string-append "node_modules/" name)
                                                destination
                                                #:select? (lambda (file _)
                                                            (not (or (string-match "\\.(node|dll|exe|so|dylib)$" file)
                                                                     (string=? (basename file) "node-addon-api")))))))
                          '("cf-prefs" "macos-notification-state"
                            "windows-focus-assist" "registry-js" "bindings"
                            "file-uri-to-path"))
                (for-each (lambda (file)
                            (install-file file appdir))
                          '("LICENSE.txt" "NOTICE.txt"))
                (mkdir-p (string-append out "/bin"))
                (copy-file (string-append (assoc-ref inputs "electron")
                                          "/bin/electron")
                           (string-append out "/bin/mattermost-desktop"))
                (substitute* (string-append out "/bin/mattermost-desktop")
                  (((string-append runtime "/electron"))
                   (string-append appdir "/mattermost-desktop")))
                (install-file "src/assets/linux/app_icon.png"
                              (string-append out
                               "/share/icons/hicolor/512x512/apps"))
                (rename-file (string-append out
                              "/share/icons/hicolor/512x512/apps/app_icon.png")
                             (string-append out
                              "/share/icons/hicolor/512x512/apps/mattermost-desktop.png"))
                (mkdir-p (string-append out "/share/applications"))
                (call-with-output-file (string-append out
                                        "/share/applications/mattermost-desktop.desktop")
                  (lambda (port)
                    (format port
                     (string-append
                      "[Desktop Entry]~%Type=Application~%Name=Mattermost~%"
                      "Exec=~a/bin/mattermost-desktop %U~%"
                      "Icon=mattermost-desktop~%Terminal=false~%"
                      "Categories=Network;InstantMessaging;~%"
                      "MimeType=x-scheme-handler/mattermost;~%"
                      "StartupWMClass=com.Mattermost.Desktop~%")
                     out)))
                (wrap-program (string-append out "/bin/mattermost-desktop")
                  `("PATH" prefix
                    ,(map (lambda (name)
                            (string-append (assoc-ref inputs name) "/bin"))
                          '("xdg-utils" "desktop-file-utils" "glib")))
                  `("XDG_DATA_DIRS" prefix
                    (,(string-append
                       (assoc-ref inputs "gsettings-desktop-schemas") "/share")))
                  `("LD_LIBRARY_PATH" prefix
                    ,(map (lambda (name)
                            (string-append (assoc-ref inputs name) "/lib"))
                          '("libnotify" "pulseaudio" "libappindicator")))))))
          (add-after 'install 'harden-electron
            (lambda* (#:key outputs #:allow-other-keys)
              ;; Use upstream's Linux fuse policy, allowing the unpacked app
              ;; directory installed here instead of requiring an ASAR archive.
              ;; https://github.com/mattermost/desktop/blob/v6.4.2/scripts/afterpack.js
              (substitute* "scripts/afterpack.js"
                (("\\[FuseV1Options.OnlyLoadAppFromAsar\\]: true")
                 "[FuseV1Options.OnlyLoadAppFromAsar]: false"))
              (let ((appdir (string-append (assoc-ref outputs "out")
                                          "/lib/mattermost-desktop")))
                (make-file-writable
                 (string-append appdir "/mattermost-desktop"))
                (invoke "node" "-e"
                        (string-append
                         "require('./scripts/afterpack.js').default({"
                         "appOutDir: process.argv[1],"
                         "electronPlatformName: 'linux',"
                         "packager: {executableName: 'mattermost-desktop'},"
                         "targets: []});")
                        appdir))))
          (add-after 'strip 'check-electron-fuses
            (lambda* (#:key outputs #:allow-other-keys)
              ;; Check the final executable even when application tests are
              ;; disabled: a runtime upgrade must not silently undo hardening.
              (invoke "node" "-e"
                      (string-append
                       "const assert = require('node:assert/strict');"
                       "const {getCurrentFuseWire, FuseVersion, FuseV1Options: F}"
                       " = require('@electron/fuses');"
                       "getCurrentFuseWire(process.argv[1]).then(wire => {"
                       "assert.equal(wire.version, FuseVersion.V1);"
                       "for (const name of ['RunAsNode',"
                       "'EnableNodeOptionsEnvironmentVariable',"
                       "'EnableNodeCliInspectArguments',"
                       "'GrantFileProtocolExtraPrivileges',"
                       "'EnableEmbeddedAsarIntegrityValidation',"
                       "'OnlyLoadAppFromAsar'])"
                       "assert.equal(wire[F[name]], '0'.charCodeAt(0), name);"
                       "assert.equal(wire[F.EnableCookieEncryption],"
                       "'1'.charCodeAt(0), 'EnableCookieEncryption');"
                       "}).catch(error => {console.error(error); process.exit(1);});")
                      (string-append (assoc-ref outputs "out")
                                     "/lib/mattermost-desktop/mattermost-desktop"))))
          (add-after 'install 'check-installed-modules
            (lambda* (#:key outputs tests? #:allow-other-keys)
              (when tests?
                (invoke "node" "-e"
                        (string-append
                         "const {createRequire} = require('node:module');"
                         "const load = createRequire('"
                         (assoc-ref outputs "out")
                         "/lib/mattermost-desktop/resources/app/package.json');"
                         "const {externals} = require('./webpack.config.main.js');"
                         "for (const name of Object.keys(externals)) load(name);"
                         "if (load('koffi').sizeof('int') !== 4) process.exit(1);"))))))))
    (native-inputs (node-inputs 'mattermost))
    (inputs
     (list (list "bash-minimal" bash-minimal)
           (list "electron" electron-for-mattermost)
           (list "libnotify" libnotify)
           (list "libappindicator" libappindicator)
           (list "pulseaudio" pulseaudio)
           (list "glib" glib "bin")
           (list "gsettings-desktop-schemas" gsettings-desktop-schemas)
           (list "xdg-utils" xdg-utils)
           (list "desktop-file-utils" desktop-file-utils)))
    (supported-systems '("x86_64-linux"))
    (home-page "https://github.com/mattermost/desktop")
    (synopsis "Desktop client for Mattermost")
    (description
     "Mattermost Desktop connects to Mattermost workspaces with
notifications, multiple servers and desktop integration.  The application and
its Koffi native module are built from source and use the Nonguix Electron runtime.")
    (license license:asl2.0)))
