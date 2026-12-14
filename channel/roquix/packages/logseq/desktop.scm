(define-module (roquix packages logseq desktop)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix build-system gnu)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module ((roquix packages node-xyz) #:select (esbuild-0.28.2))
  #:use-module ((roquix packages npm-origins)
                #:select (npm-@js-joda/core@3.2.0 npm-formdata-polyfill@4.0.10))
  #:export (install-desktop-libraries prune-browser-bundles))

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

(define install-desktop-libraries
  #~(begin
      (for-each
       (lambda (dir files)
         (with-directory-excursion (string-append "node_modules/" dir)
           (for-each
            (lambda (file)
              (let ((target (substring file (1+ (string-length files)))))
                (delete-file target)
                (copy-file file target)))
            (find-files files "[.](m?js)$"))))
       '("@js-joda/core" "web-streams-polyfill" "formdata-polyfill")
       (list #$js-joda #$streams #$formdata))
      (invoke "node" "--input-type=module" "-e"
              "import {FormData, Request} from 'node-fetch';
               const form = new FormData();
               form.append('key', 'value');
               const req = new Request('https://example.invalid', {method: 'POST', body: form});
               if (!(await req.text()).includes('value')) throw Error('multipart encoding failed');")))

(define prune-browser-bundles
  #~(for-each
     (lambda (dir)
       (let ((path (string-append "node_modules/" dir)))
         (when (file-exists? path)
           (for-each delete-file (find-files path "[.]min[.]js$")))))
     '("ipaddr.js" "@fastify/proxy-addr/node_modules/ipaddr.js"
       "sprintf-js" "dequal" "base64-js" "web-streams-polyfill"
       "@js-joda/core" "js-yaml")))
