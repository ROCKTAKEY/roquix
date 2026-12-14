(define-module (roquix packages logseq browser)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((roquix packages node-xyz) #:select (esbuild-0.28.2))
  #:export (build-browser-scripts))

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
   (source "helper"
           "https://registry.npmjs.org/@babel/helper-plugin-utils/-/helper-plugin-utils-7.27.1.tgz"
           "0wg5rsi8z7smhcgmsmzfaxp3v1sdjlhx330lsz1m1pchb1369439")
   (source "strip"
           "https://registry.npmjs.org/@babel/plugin-transform-flow-strip-types/-/plugin-transform-flow-strip-types-7.27.1.tgz"
           "1iq9v9ymk4dd3vfjwqqk6rbz82njb06ldgwzxz1971db066mydyb")
   (source "syntax"
           "https://registry.npmjs.org/@babel/plugin-syntax-flow/-/plugin-syntax-flow-7.27.1.tgz"
           "070cm9qvbf2504w2pp20c2az7r9kxpvzqzrckkv9w29sksgck4wj")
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
   (source "capacitor"
           "https://codeload.github.com/ionic-team/capacitor/tar.gz/591d300a69d4b1c9fccbf0b6f27135bd427b6726"
           "0pkrq40zzj8flcv410hh3l5wxg1al0hb3lrb5g1fw8y88nvjqi6b")
   (source "navigation"
           "https://codeload.github.com/Cap-go/capacitor-navigation-bar/tar.gz/c5d9bd540602a0e5e37282ca25b1dc035fe82b7f"
           "1fz308czw821c9zmjkg92vcflgg0gfriv2zbkshk6r376zayd5zh")
   (source "intent"
           "https://codeload.github.com/carsten-klaffke/send-intent/tar.gz/eb64da9717b10b694bcd77e692d15d053cf5a17b"
           "1sfcd6q3xhlsqxlhc84bw5izyigcq86ndglsm8ny60sfiycc3pz0")
   (source "facebook"
           "https://codeload.github.com/facebook/react/tar.gz/v17.0.2"
           "08dmwiwyzxz19h7wpr5klxbs2596fi0w69v6l1jmmsawqdzagp2p")
   ;; The OG JavaScript API matches 1.96.0. The newer icon font lock
   ;; has 112 renamed or removed exports.
   (source "tabler"
           "https://registry.npmjs.org/@tabler/icons/-/icons-1.96.0.tgz"
           "0c094sgzfx8d8p7p78yqgv34r4s0r4iqm988x00wbx47c0rzvy0z")
   (source "roarr"
           "https://codeload.github.com/gajus/roarr/tar.gz/449dd3d7c10fd87a7c9f332bc3a18b4cd0426418"
           "14625vwwr9n5qw255qixjx487ryicwv32zlglppyzdia7sq4p97d")
   (source "global-agent"
           "https://codeload.github.com/gajus/global-agent/tar.gz/ee7d160ad5547738a6e0d6ce3a352d53f28add14"
           "17iqm0n6r9ib98vpf7b7whs968m22nimndalfsw5w79v007zk2h9")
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
   (source "fitty"
           "https://codeload.github.com/rikschennink/fitty/tar.gz/2.4.2"
           "0r4mbsy83v7pgsh96i9lg1syppzfcwh73y1hi4zk0485zj2js510")))

(define db-sources
  (list
   (source "capacitor"
           "https://codeload.github.com/ionic-team/capacitor/tar.gz/c3b666fefeb3741f57c8933cbf4577004bc43534"
           "0fpigv3prsfpsa8h04ynpagfy6d7qx3ycryn2hc5yxy4x4kcpl5x")
   (source "facebook"
           "https://codeload.github.com/facebook/react/tar.gz/v19.2.6"
           "1fdrfysx23diyry2zaidxf2byrxnzjmrid56gy7rr4afcym94xg1")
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

;; Use the browser forks selected by scripts/rollup/forks.js. Do not
;; minify these modules before Shadow runs Closure's optimization passes.
(define (compile-react edition)
  #~(let ((root "./assets/facebook/packages/")
          (og? #$(eq? edition 'og)))
      (define (alias name target)
        (string-append "--alias:" name "=" root target))
      (define (compile entry . options)
        (let ((dest (string-append "node_modules/" entry ".js")))
          (delete-file dest)
          (apply invoke "esbuild" (string-append root entry ".js")
                 "--bundle" "--target=es2015" "--format=cjs"
                 ;; React publishes plain CommonJS objects, without __esModule.
                 "--footer:js=module.exports={...module.exports}"
                 "--define:__DEV__=false" "--define:__PROFILE__=false"
                 "--define:__EXPERIMENTAL__=false" "--define:__VARIANT__=false"
                 "--define:__EXTENSION__=false"
                 (string-append "--outfile=" dest)
                 (append (map (lambda (name) (alias name name))
                              (if og? '("shared" "react-reconciler")
                                  '("shared" "react-reconciler" "react-client"
                                    "react-dom-bindings")))
                         options))))
      (compile "react/index" (alias "react" "react")
               (alias "shared/ReactSharedInternals"
                      (if og? "react/src/ReactSharedInternals.js"
                          "react/src/ReactSharedInternalsClient.js")))
      (compile "react/jsx-runtime" "--external:react")
      (compile "scheduler/index" (alias "scheduler" "scheduler"))
      (apply compile "react-dom/index" "--external:react" "--external:scheduler"
             (alias "react-dom" "react-dom")
             (if og? '()
                 (list (alias "shared/ReactDOMSharedInternals"
                              "react-dom/src/ReactDOMSharedInternals.js"))))
      (unless og?
        (compile "react-dom/client" "--external:react" "--external:react-dom"
                 "--external:scheduler"))))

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
          (mkdir-p "assets/node_modules/@babel")
          (symlink "../../helper" "assets/node_modules/@babel/helper-plugin-utils")
          (symlink "../../syntax" "assets/node_modules/@babel/plugin-syntax-flow")
          (when (string=? #$(symbol->string edition) "og")
            (invoke "python3" #$(script "icons.py")))
          (copy-file #$(script "browser.cjs") "browser.cjs")
          (setenv "PATH" (string-append #$esbuild-0.28.2 "/bin:" (getenv "PATH")))
          (invoke "node" "--preserve-symlinks" "browser.cjs" #$(symbol->string edition) "react")
          #$(compile-react edition)
          (invoke "python3" #$(script "build-capacitor.py"))
          (invoke "node" "--preserve-symlinks" "browser.cjs" #$(symbol->string edition)))
        ;; syncResourceFile installs the new bundles. Keep the other gulp
        ;; inputs (fonts, stylesheets, PDF.js, SQLite and Amplify) intact.
        (substitute* "gulpfile.js"
          (("^[ ]*'node_modules/[^']+\\.js',") "")))))
