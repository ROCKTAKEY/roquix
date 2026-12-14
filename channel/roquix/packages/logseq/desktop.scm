(define-module (roquix packages logseq desktop)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix build-system gnu)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module ((roquix packages node-xyz) #:select (esbuild-0.28.2))
  #:use-module ((roquix packages typescript) #:select (typescript-5))
  #:use-module ((roquix packages npm-origins)
                #:select (npm-@js-joda/core@3.2.0 npm-formdata-polyfill@4.0.10
                          npm-ajv@8.17.1 npm-ajv@8.18.0 npm-ajv-formats@3.0.1
                          npm-ip-address@9.0.5 npm-ip-address@10.1.0
                          npm-electron-deeplink@1.0.10 npm-data-uri-to-buffer@4.0.1
                          npm-eventsource@3.0.7 npm-eventsource-parser@3.0.7))
  #:export (install-desktop-libraries check-formdata prune-browser-bundles))

;; Each output overlays the corresponding npm distribution. The lock still
;; supplies its manifest, subpath exports and uncompiled sources.
(define (distribution name version source home-page synopsis license build)
  (package
    (name name)
    (version version)
    (source source)
    (build-system gnu-build-system)
    (native-inputs (list esbuild-0.28.2))
    (arguments
     (list #:tests? #f ; Exercised with their consumers in Logseq.
           #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (delete 'install)
               (replace 'build
                 (lambda _
                   (define (bundle entry file format . flags)
                     (apply invoke "esbuild" entry "--platform=node" "--minify"
                            "--bundle" (string-append "--format=" format)
                            (string-append "--outfile=" #$output "/" file) flags))
                   #$build)))))
    (home-page home-page)
    (synopsis synopsis)
    (description (string-append synopsis ".  This package provides the JavaScript
distribution files for use with the upstream npm package."))
    (license license)))

(define js-joda
  (distribution
   "node-js-joda-core" "3.2.0" npm-@js-joda/core@3.2.0
   "https://js-joda.github.io/js-joda/" "Date and time library for JavaScript"
   license:bsd-3
   #~(begin
       (bundle "src/js-joda.js" "dist/js-joda.js" "cjs")
       (bundle "src/js-joda.js" "dist/js-joda.esm.js" "esm"))))

(define streams
  (distribution
   "node-web-streams-polyfill" "3.3.3"
   (origin
     (method url-fetch)
     (uri "https://codeload.github.com/MattiasBuelens/web-streams-polyfill/tar.gz/v3.3.3")
     (file-name "logseq-streams.tar.gz")
     (sha256 (base32 "1rq2w5lhp4hkgbkjb22d1p0pi644irnhyi4fg63rl0v3aw9797hx")))
   "https://github.com/MattiasBuelens/web-streams-polyfill"
   "Implementation of the Web Streams API" license:expat
   #~(for-each
      (lambda (entry)
        (for-each
         (lambda (extension format)
           (let ((file (string-append "dist/" entry extension)))
             (bundle (string-append "src/" entry ".ts") file format
                     "--define:DEBUG=false" "--alias:@@target=./src/target/es2018")
             ;; All entry points target the same Electron runtime.
             (for-each
              (lambda (suffix)
                (copy-file (string-append #$output "/" file)
                           (string-append #$output "/dist/" entry suffix extension)))
              '(".es6" ".es2018"))))
         '(".js" ".mjs") '("cjs" "esm")))
      '("polyfill" "ponyfill"))))

(define formdata
  (distribution
   "node-formdata-polyfill" "4.0.10" npm-formdata-polyfill@4.0.10
   "https://github.com/jimmywarting/FormData" "FormData polyfill and multipart encoder"
   license:expat
   #~(begin
       ;; node-fetch imports this ESM entry explicitly.
       (call-with-output-file "esm.js"
         (lambda (port)
           (display "export const FormData = globalThis.FormData;
export {formDataToBlob} from './formdata-to-blob.js';" port)))
       (bundle "esm.js" "esm.min.js" "esm")
       (invoke "esbuild" "FormData.js" "--minify"
               (string-append "--outfile=" #$output "/formdata.min.js")))))

(define (commonjs directory interop?)
  #~(apply invoke #$(file-append typescript-5 "/bin/tsc")
           "--noCheck" "--target" "es2020" "--module" "commonjs"
           "--rootDir" #$directory "--outDir" (string-append #$output "/dist")
           (append (if #$interop? '("--esModuleInterop") '())
                   (find-files #$directory "[.]ts$"))))

(define (ajv version archive)
  (distribution "node-ajv" version archive "https://ajv.js.org"
                "JSON Schema validator" license:expat (commonjs "lib" #f)))

(define (ip-address version archive)
  (distribution "node-ip-address" version archive "https://github.com/beaugunderson/ip-address"
                "IPv4 and IPv6 address parser" license:expat (commonjs "src" #t)))

(define formats
  (distribution "node-ajv-formats" "3.0.1" npm-ajv-formats@3.0.1
                "https://github.com/ajv-validator/ajv-formats"
                "Format validators for Ajv" license:expat (commonjs "src" #f)))

(define deeplink
  (distribution "node-electron-deeplink" "1.0.10" npm-electron-deeplink@1.0.10
                "https://www.npmjs.com/package/electron-deeplink"
                "Protocol handlers for Electron" license:expat (commonjs "src" #t)))

(define data-uri
  (distribution "node-data-uri-to-buffer" "4.0.1" npm-data-uri-to-buffer@4.0.1
                "https://github.com/TooTallNate/node-data-uri-to-buffer"
                "Data URI decoder for Node" license:expat
                #~(bundle "src/index.ts" "dist/index.js" "esm" "--packages=external")))

(define (eventsource name archive home synopsis entries)
  (distribution
   name "3.0.7" archive home synopsis license:expat
   #~(for-each
      (lambda (entry)
        (let ((source (string-append "src/" entry ".ts"))
              (output (string-append "dist/" entry)))
          (bundle source (string-append output ".js") "esm" "--packages=external")
          (bundle source (string-append output ".cjs") "cjs" "--packages=external")))
      '#$entries)))

(define og-libraries
  (list (ajv "8.17.1" npm-ajv@8.17.1) formats
        (ip-address "9.0.5" npm-ip-address@9.0.5) deeplink))

(define db-libraries
  (list (ajv "8.18.0" npm-ajv@8.18.0) formats
        (ip-address "10.1.0" npm-ip-address@10.1.0) data-uri
        (eventsource "node-eventsource" npm-eventsource@3.0.7
                     "https://github.com/EventSource/eventsource"
                     "EventSource client" '("index"))
        (eventsource "node-eventsource-parser" npm-eventsource-parser@3.0.7
                     "https://github.com/rexxars/eventsource-parser"
                     "Parser for server-sent events" '("index" "stream"))
        js-joda streams formdata))

(define (install-desktop-libraries edition)
  (let ((libraries (if (eq? edition 'og) og-libraries db-libraries)))
    #~(for-each
       (lambda (dir files)
         (with-directory-excursion (string-append "node_modules/" dir)
           (for-each
            (lambda (file)
              (let ((target (substring file (1+ (string-length files)))))
                (delete-file target)
                (copy-file file target)))
            (find-files files "[.]([cm]?js)$"))))
       '#$(map (lambda (pkg)
                 (if (eq? pkg js-joda) "@js-joda/core"
                     (substring (package-name pkg) 5)))
               libraries)
       (list #$@libraries))))

(define check-formdata
  #~(invoke "node" "--input-type=module" "-e"
              "import {FormData, Request} from 'node-fetch';
               const form = new FormData();
               form.append('key', 'value');
               const req = new Request('https://example.invalid', {method: 'POST', body: form});
               if (!(await req.text()).includes('value')) throw Error('multipart encoding failed');"))

(define prune-browser-bundles
  #~(for-each
     (lambda (dir)
       (let ((path (string-append "node_modules/" dir)))
         (when (file-exists? path)
           (for-each delete-file (find-files path "[.]min[.]js$")))))
     '("ipaddr.js" "@fastify/proxy-addr/node_modules/ipaddr.js"
       "sprintf-js" "dequal" "base64-js" "web-streams-polyfill"
       "@js-joda/core" "js-yaml")))
