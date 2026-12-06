(define-module (roquix packages voicevox)
  #:use-module (gcrypt base16)
  #:use-module (roquix build-system container-launcher)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages fontutils)
  #:use-module (gnu packages fonts)
  #:use-module (gnu packages pulseaudio)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages compression)
  #:use-module ((roquix packages pnpm) #:prefix roquix:)
  #:use-module ((roquix npm-archive) #:select (npm-archive-url))
  #:use-module (roquix build-system node)
  #:use-module (roquix packages node-sources)
  #:use-module (roquix packages voicevox native)
  #:use-module (gnu packages node)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module (roquix packages voicevox-engine)
  #:use-module (nongnu packages electron))

(define voicevox-version "0.26.3")

(define (editor-resource file hash)
  (origin
    (method url-fetch)
    (uri (string-append "https://raw.githubusercontent.com/VOICEVOX/"
                        "voicevox_resource/0.26.1/editor/" file ".md"))
    (sha256 (base16-string->bytevector hash))))

(define editor-terms
  (editor-resource "README"
                   "bb156a4362cac1b6716a0e96d3548790244371005b8c7cab98fded54a3f0c6ce"))

(define editor-acknowledgments
  (editor-resource "ACKNOWLEDGMENTS"
                   "d67c94893b034e6378607cc088b73778207bc8ff7217f32fe75e6596852cd719"))

(define editor-privacy
  (editor-resource "PRIVACYPOLICY"
                   "a1f0a5a633ae065ff10db5e425448f00db39fbc1ad53467959a9e5e868fac2ee"))

(define voicevox-source
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/VOICEVOX/voicevox/tar.gz/refs/tags/"
                        voicevox-version))
    (file-name (string-append "voicevox-" voicevox-version ".tar.gz"))
    (sha256 (base32 "1c4b3a9hg58hwbd0frqd31bpl6gmpbbv4k9mz5ba83ifd0il30jq"))))

(define (binding-override scope producer filename)
  (let* ((name (string-append scope "/binding-linux-x64-gnu"))
         (url (npm-archive-url name (package-version producer))))
    (cons url (pack-npm-archive #:producer producer #:npm-name name
                                #:native-entry filename #:license "MIT"))))

(define electron-for-voicevox
  (package
    (inherit electron-41)
    (version "42.11.18")
    (source
     (origin
       (method url-fetch/zipbomb)
       (uri (string-append "https://github.com/electron/electron/releases/download/v"
                           version "/electron-v" version "-linux-x64.zip"))
       (sha256 (base16-string->bytevector
                "c703693e5df41a413dd0464888bbabc8537a7000fb6d6e4f027fea0e90481a96"))))))

(define editor-payload
  (package
    (name "voicevox")
    (version voicevox-version)
    (source voicevox-source)
    (supported-systems '("x86_64-linux"))
    (build-system node-lock-build-system)
    (native-inputs
     (modify-inputs
         (node-inputs 'voicevox
                      #:overrides
                      (list (binding-override "@rolldown" voicevox-rolldown
                                              "rolldown-binding.linux-x64-gnu.node")
                            (binding-override "@oxc-parser" voicevox-oxc-parser
                                              "parser.linux-x64-gnu.node")
                            (binding-override "@oxc-resolver" voicevox-oxc-resolver
                                              "resolver.linux-x64-gnu.node")))
       (prepend roquix:pnpm)))
    (inputs (list electron-for-voicevox voicevox-engine-payload 7zip bash-minimal))
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'install-node-inputs 'configure-voicevox
            (lambda _
              (use-modules (ice-9 textual-ports))
              (setenv "HOME" (getcwd))
              ;; Select the locked JavaScript Sass compiler for Vite.
              (delete-file-recursively (canonicalize-path "node_modules/sass-embedded"))
              ;; fast-base64 ships both JavaScript source and an inlined
              ;; WebAssembly module. The JS implementation has the same API.
              (substitute* '("src/store/audio.ts" "src/helpers/base64Helper.ts"
                             "src/@types/fast-base64.d.ts")
                (("\"fast-base64\"") "\"fast-base64/js\""))
              (with-output-to-file "public/policy.md"
                (lambda ()
                  (display (call-with-input-file #$editor-terms get-string-all))
                  (newline)
                  (display (call-with-input-file #$editor-acknowledgments
                             get-string-all))))
              (copy-file #$editor-privacy "public/privacyPolicy.md")
              (copy-file "build/.env.embed-engine.linux" ".env")
              (substitute* ".env"
                (("vv-engine/run")
                 #$(file-append voicevox-engine-payload "/bin/voicevox-engine")))
              ;; Electron receives the application directory before project files.
              (substitute* "src/backend/electron/main.ts"
                (("process.argv.slice\\(1\\)") "process.argv.slice(2)"))
              (substitute* "src/backend/electron/vvppFile.ts"
                (("sevenZipPath = path.join.*;")
                 (string-append "sevenZipPath = '"
                                #$(file-append 7zip "/bin/7z") "';")))
              (substitute* "package.json" (("999.999.999") #$version))
              (setenv "ELECTRON_OVERRIDE_DIST_PATH"
                      #$(file-append electron-for-voicevox "/share/electron"))))
          (replace 'build
            (lambda _
              (mkdir-p "vendored/7z")
              (symlink #$(file-append 7zip "/bin/7z") "vendored/7z/7zzs")
              (symlink #$(file-append 7zip "/share/doc/7zip/License.txt")
                       "vendored/7z/License.txt")
              (invoke "node" "tools/generateLicenses.ts" "-o" "public/licenses.json")
              (setenv "VITE_TARGET" "electron")
              (setenv "npm_package_name" "voicevox")
              (setenv "npm_package_version" #$version)
              (invoke "node" "node_modules/vite/bin/vite.js" "build")))
          (replace 'check
            (lambda _
              (invoke "node" "-e"
                      "const { createRequire } = require('node:module');
const testUtils = createRequire(require.resolve('@vue/test-utils'));
const beautify = createRequire(testUtils.resolve('js-beautify'));
const parsed = beautify('editorconfig').parseString('root=true');
require('node:assert/strict').deepEqual(parsed, [[null, { root: 'true' }]]);")
              (invoke "node" "node_modules/vue-tsc/bin/vue-tsc.js" "--noEmit")))
          (replace 'install
            (lambda _
              (let ((app (string-append #$output "/share/voicevox"))
                    (bin (string-append #$output "/bin")))
                (copy-recursively "dist" (string-append app "/dist"))
                (install-file "package.json" app)
                (install-file "LGPL_LICENSE"
                              (string-append #$output "/share/doc/voicevox-"
                                             #$version))
                (mkdir-p (string-append #$output "/share/applications"))
                (call-with-output-file
                    (string-append #$output "/share/applications/voicevox.desktop")
                  (lambda (port)
                    (format port "[Desktop Entry]
Type=Application
Name=VOICEVOX
Exec=voicevox %f
Icon=~a/dist/icon.png
Categories=AudioVideo;Audio;
" app)))
                (mkdir-p bin)
                (call-with-output-file (string-append bin "/voicevox")
                  (lambda (port)
                    (format port "#!~a~%exec ~a ~a \"$@\"~%"
                            #$(file-append bash-minimal "/bin/sh")
                            #$(file-append electron-for-voicevox "/bin/electron")
                            app)))
                (chmod (string-append bin "/voicevox") #o555)))))))
    (home-page "https://voicevox.hiroshiba.jp/")
    (synopsis "Japanese speech and singing editor")
    (description "VOICEVOX edits Japanese speech and song projects and renders
audio using its bundled local VOICEVOX Engine.")
    (license license:lgpl3)))

(define-public voicevox
  (package
    (inherit editor-payload)
    (source #f)
    (build-system container-launcher-build-system)
    (native-inputs '())
    (inputs (list dbus pulseaudio fontconfig font-dejavu font-ipa))
    (arguments
     (list #:payload editor-payload
           #:executable "voicevox"
           #:desktop-application "voicevox"
           #:desktop-audio? #t
           #:desktop-portals '(FileChooser)
           #:set-environment
           (list (cons "LD_LIBRARY_PATH" (file-append pulseaudio "/lib"))
                 (cons "FONTCONFIG_FILE"
                       (file-append fontconfig "/etc/fonts/fonts.conf")))))))
