(define-module (roquix build proton-mail)
  #:use-module (guix build utils)
  #:use-module (ice-9 match)
  #:export (build-desktop))

(define (build-desktop license-dir desktop-dir)
  (define modules "applications/inbox-desktop/node_modules")
  (rename-file "desktop-tools/node_modules" modules)
  (symlink modules "node_modules")
  (for-each
   (lambda (name)
     (mkdir-p "node_modules/@proton")
     (symlink (canonicalize-path (string-append "packages/" name))
              (string-append "node_modules/@proton/" name)))
   '("shared" "metrics" "utils" "colors"))
  (with-directory-excursion modules
    (for-each (lambda (file)
                (install-file file (string-append license-dir "/" (dirname file))))
              (find-files "." "^(LICENSE|LICENCE|COPYING|NOTICE)([.-].*)?$")))
  (with-directory-excursion "packages/colors"
    (delete-file-recursively "themes/dist")
    (mkdir-p "themes/dist")
    (invoke "esbuild" "gen-themes-cli.ts" "--platform=node" "--bundle"
            "--packages=external" "--outfile=gen-themes.cjs")
    (invoke "node" "gen-themes.cjs"))
  (with-directory-excursion "applications/inbox-desktop"
    (patch-shebang (canonicalize-path "node_modules/.bin/electron-forge"))
    (substitute* "node_modules/@sentry/electron/main/integrations/preload-injection.js"
      (("require[.]resolve[(]'[.][.]/[.][.]/preload/default[.]js'[)]")
       "require('path').join(__dirname, require('../../preload/default.js?preload-file'))"))
    (substitute* "webpack.main.config.ts"
      (("rules: \\[")
       "rules: [{ resourceQuery: /preload-file/, type: 'asset/resource', generator: { filename: 'native_modules/default.js', publicPath: '' } },"))
    (substitute* "webpack.rules.ts"
      (("^ *exclude: .*") "        exclude: /[.]webpack/,\n"))
    (substitute* "forge.config.ts"
      (("mimeType: [[]") "mimeType: [\"x-scheme-handler/proton-inbox\", ")
      (("packagerConfig: [{]")
       "packagerConfig: { electronZipDir: process.env.ELECTRON_ZIP_DIR,")
      (("config: rendererConfig,") "config: { ...rendererConfig, plugins: [] },"))
    (setenv "PATH" (string-append (canonicalize-path "node_modules/.bin") ":" (getenv "PATH")))
    (invoke "npm" "run" "make" "--" "--targets=@electron-forge/maker-deb")
    (match (find-files "out/make" "\\.deb$")
      ((deb)
       (invoke "dpkg-deb" "--extract" deb "debian")
       (install-file "debian/usr/share/applications/proton-mail.desktop" desktop-dir)))))
