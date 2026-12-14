(define-module (roquix packages logseq browser)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((roquix packages node-xyz) #:select (esbuild-0.28.2))
  #:export (build-browser-scripts prepare-desktop-modules))

;; Sources absent from the two renderer locks. Use the release sources
;; instead of the browser bundles in the corresponding npm archives.
;; When either renderer lock changes, compare these pins with the scripts
;; copied by gulpfile.js and their resolved versions. Exercise the generated
;; bundles in Electron with sh tests/logseq-desktop.sh.
(define (source name url hash)
  (list name (origin
               (method url-fetch)
               (uri url)
               (file-name (string-append "logseq-" name ".tar.gz"))
               (sha256 (base32 hash)))))

(define common-sources
  (list
   (source "html"
           "https://codeload.github.com/niklasvh/html2canvas/tar.gz/v1.4.1"
           "19bc434nwkhb56aas4c995ba52v1r38ix0cylrk1f1rbkgivwrgq")
   (source "interact"
           "https://codeload.github.com/taye/interact.js/tar.gz/v1.10.27"
           "00sw4xgpscacvhnvxlr6vchdnas5qrkx0qzmh6dmxzhgrj15m8xc")
   (source "portal"
           "https://codeload.github.com/wmhilton/magic-portal/tar.gz/e209e7132b55d5e68aef282f877a10a9e791e5b6"
           "1qinsc1w31mgx2aicjcjg73rr0paa27gldnm1h52fy38fjxg4fag")))

(define og-sources
  (list
   ;; The OG JavaScript API matches 1.96.0. The newer icon font lock
   ;; has 112 renamed or removed exports.
   (source "tabler"
           "https://registry.npmjs.org/@tabler/icons/-/icons-1.96.0.tgz"
           "0c094sgzfx8d8p7p78yqgv34r4s0r4iqm988x00wbx47c0rzvy0z")
   (source "hl10"
           "https://codeload.github.com/highlightjs/highlight.js/tar.gz/10.4.1"
           "0bca2f0fbdls4xanmd5gq3mwnf8skplrnbylbm1dbvcdxqh286k2")
   (source "glide"
           "https://registry.npmjs.org/@glidejs/glide/-/glide-3.6.0.tgz"
           "08q2ix4p6vq57mkh6pxszjp2jnfabr6m56ysiww7ny7lp7mg6dj4")
   (source "svelte"
           "https://registry.npmjs.org/svelte/-/svelte-3.59.2.tgz"
           "1biljky6s7hzafm1ihwzf7jhd652gn11ck58hjh1lhpca33lq81q")
   (source "freeze10"
           "https://registry.npmjs.org/deep-freeze-es6/-/deep-freeze-es6-1.4.1.tgz"
           "0hxn5fxrms4v9qfv03cc5hx8hh21ddnfijrrbndd5mvz0lr95pjv")
   (source "helper"
           "https://registry.npmjs.org/@babel/helper-plugin-utils/-/helper-plugin-utils-7.27.1.tgz"
           "0wg5rsi8z7smhcgmsmzfaxp3v1sdjlhx330lsz1m1pchb1369439")
   (source "strip"
           "https://registry.npmjs.org/@babel/plugin-transform-flow-strip-types/-/plugin-transform-flow-strip-types-7.27.1.tgz"
           "1iq9v9ymk4dd3vfjwqqk6rbz82njb06ldgwzxz1971db066mydyb")
   (source "syntax"
           "https://registry.npmjs.org/@babel/plugin-syntax-flow/-/plugin-syntax-flow-7.27.1.tgz"
           "070cm9qvbf2504w2pp20c2az7r9kxpvzqzrckkv9w29sksgck4wj")
   (source "fitty"
           "https://codeload.github.com/rikschennink/fitty/tar.gz/2.4.2"
           "0r4mbsy83v7pgsh96i9lg1syppzfcwh73y1hi4zk0485zj2js510")))

(define db-sources
  (list
   (source "streams"
           "https://codeload.github.com/MattiasBuelens/web-streams-polyfill/tar.gz/v3.3.3"
           "1rq2w5lhp4hkgbkjb22d1p0pi644irnhyi4fg63rl0v3aw9797hx")
   (source "hl11"
           "https://codeload.github.com/highlightjs/highlight.js/tar.gz/11.11.1"
           "08pzam64ibl0mds0aw1rkz9bvqhpzy28zhzl1pyhqx0mp5kainz7")
   (source "marked"
           "https://codeload.github.com/markedjs/marked/tar.gz/v17.0.6"
           "094qdlxmai82vxql9byfd8zzkp55gc747ah8628adazmjbwjwr7b")
   (source "freeze11"
           "https://registry.npmjs.org/deep-freeze-es6/-/deep-freeze-es6-3.0.2.tgz"
           "1zfg5x0cizyvrpc82nawfxjczbz1ng6l2d9jp8n5lcc1mh2kw910")))

(define (script name)
  (local-file (canonicalize-path
               (search-path %load-path
                            (string-append "roquix/packages/logseq/" name)))))

(define (build-browser-scripts edition)
  (let ((sources (append common-sources (if (eq? edition 'og) og-sources db-sources))))
    #~(begin
        ;; Keep auxiliary build sources outside the renderer's module search.
        (mkdir ".browser")
        (with-directory-excursion ".browser"
          (symlink "../node_modules" "node_modules")
          (symlink "../resources" "resources")
          (for-each
           (lambda (name archive)
             (let ((dir (string-append "assets/" name)))
               (mkdir-p dir)
               (invoke "tar" "xf" archive "--strip-components=1" "-C" dir)))
           '#$(map car sources) (list #$@(map cadr sources)))
          (when (string=? #$(symbol->string edition) "og")
            (mkdir-p "assets/node_modules/@babel")
            (symlink "../../helper" "assets/node_modules/@babel/helper-plugin-utils")
            (symlink "../../syntax" "assets/node_modules/@babel/plugin-syntax-flow")
            (invoke "python3" #$(script "icons.py")))
          (copy-file #$(script "browser.cjs") "browser.cjs")
          (setenv "PATH" (string-append #$esbuild-0.28.2 "/bin:" (getenv "PATH")))
          (invoke "node" "--preserve-symlinks" "browser.cjs" #$(symbol->string edition)))
        ;; syncResourceFile installs the new bundles. Keep the other gulp
        ;; inputs (fonts, stylesheets, PDF.js, SQLite and Amplify) intact.
        (substitute* "gulpfile.js"
          (("^[ ]*'node_modules/[^']+\\.js',") "")))))

(define prepare-desktop-modules
  #~(begin
      (invoke "node" #$(script "desktop.cjs"))
      ;; Remove the optional browser bundles unused by these Node packages.
      (for-each
       (lambda (dir)
         (let ((path (string-append "node_modules/" dir)))
           (when (file-exists? path)
             (for-each delete-file (find-files path "[.]min[.]js$")))))
       '("ipaddr.js" "@fastify/proxy-addr/node_modules/ipaddr.js"
         "sprintf-js" "dequal" "base64-js" "web-streams-polyfill"
         "@js-joda/core" "js-yaml"))
      (when (file-exists? "node_modules/formdata-polyfill")
        (with-directory-excursion "node_modules/formdata-polyfill"
          ;; node-fetch imports this ESM entry explicitly. Use the runtime's
          ;; FormData implementation and the upstream multipart encoder.
          (delete-file "esm.min.js")
          (delete-file "formdata.min.js")
          (call-with-output-file "esm.js"
            (lambda (port)
              (display "export const FormData = globalThis.FormData;
export {formDataToBlob} from './formdata-to-blob.js';" port)))
          (invoke "esbuild" "esm.js" "--bundle" "--format=esm" "--minify"
                  "--outfile=esm.min.js")
          (delete-file "esm.js")
          (invoke "esbuild" "FormData.js" "--minify" "--outfile=formdata.min.js"))
        (invoke "node" "--input-type=module" "-e"
                "import {FormData, Request} from 'node-fetch';
                 const form = new FormData();
                 form.append('key', 'value');
                 const req = new Request('https://example.invalid', {method: 'POST', body: form});
                 if (!(await req.text()).includes('value')) throw Error('multipart encoding failed');"))))
