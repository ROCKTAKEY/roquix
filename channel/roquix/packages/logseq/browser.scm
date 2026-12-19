(define-module (roquix packages logseq browser)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((gnu packages web) #:select (sassc))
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
   (source "dom"
           "https://codeload.github.com/react-bootstrap/dom-helpers/tar.gz/v5.2.1"
           "06408c97x861qa2m58jh1k5zmnfjvycajbj6k9z4q0b40w2sjhzk")
   ;; Both locks use react-is 16, independent of the renderer React major.
   (source "react-is"
           "https://codeload.github.com/facebook/react/tar.gz/v16.13.1"
           "1bqd1bk5xiy5a4vfwql5a0vqmn577iq1pfbj86bhy1r24djmv4j8")
   (source "fflate"
           "https://codeload.github.com/101arrowz/fflate/tar.gz/58ae4f2b02200472e8cd5500e66c21830d87da0f"
           "0nvrb69g45a42f7kzg1kqj42sblfk4cssy64ghw45dj2pvz18mm0")
   (source "ismobilejs"
           "https://codeload.github.com/kaimallea/isMobile/tar.gz/5cc13e5e237ae906d772a0173298b82a10e51a38"
           "0jwgga56s3shlrjl2xfcyr7nvplf1l6z2j5mh8h4la339qznal5w")
   (source "use-composed-ref"
           "https://codeload.github.com/Andarist/use-composed-ref/tar.gz/ea2c9d969f2f90a349f4c99338b806423824cea2"
           "165gy8j80fm4p6xvm651x9vbidxc5n8awg9pm1px53v8v9v9s8bq")
   (source "use-latest"
           "https://codeload.github.com/Andarist/use-latest/tar.gz/9e340f16a13f8c142ade00bc45d760310bc03ea6"
           "1mrypjrjy7556d201mh78z3q1swmb1qlyf57kk1gh7lxw9drf34k")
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
   (source "cull"
           "https://codeload.github.com/SukantPal/pixi-essentials/tar.gz/5809b93096fcaaf0345cca1ba0a05faed3814bc6"
           "0spwc0f1vp2672f25lx5zzx2b190z8ff6n3hcps834z9kjiy6b6q")
   (source "dayjs"
           "https://codeload.github.com/iamkun/dayjs/tar.gz/v1.11.13"
           "0lhs4nmd9kkq7kvy565r85ka8wi8bgfjrk9c0z1c41zdprniysqc")
   (source "transition"
           "https://codeload.github.com/reactjs/react-transition-group/tar.gz/v4.3.0"
           "19yzgg5cnyvi9081zq9lmsf0987clx8vhqvxbcm6wgl1c3ylklwh")
   (source "colors"
           "https://registry.npmjs.org/css-color-names/-/css-color-names-1.0.1.tgz"
           "0a9xvr8fipprzqrad86g6l5s2406f0lwa1j6i02jgl5yn7336fxn")
   (source "diff"
           "https://codeload.github.com/kpdecker/jsdiff/tar.gz/d358a573dc38fb89dd5ee296805e29f75c932a58"
           "0qpl1x51jy5lx34s9193f18c9fj8d23c30plczj3phg98ph53lb7")
   (source "fuse.js"
           "https://codeload.github.com/krisk/Fuse/tar.gz/36f1185f25980a60e9cbf6c91dc27dd2771d077b"
           "0vp0v5x03x6c1rkcr9phpkhlyvzzjjp8ga57rw4wr3cijsjs7779")
   (source "mergeable"
           "https://registry.npmjs.org/is-mergeable-object/-/is-mergeable-object-1.1.0.tgz"
           "1fh5xknsgf03x7nqwxfbrrs6ikgvlf23g1idzgmnbxq37kiqw5d6")
   (source "react-resize-context"
           "https://codeload.github.com/LeetCode-OpenSource/react-resize-context/tar.gz/1828235fd9fc0d274b1cf2d840b72d7b803e83e5"
           "0i32043lxzmbs871gbp7xqzl3cdkl43xiq22ilc3yy1da4xinchr")
   (source "react-textarea-autosize"
           "https://codeload.github.com/Andarist/react-textarea-autosize/tar.gz/daafd31b779eef95f0db298ef3ab0814e09d2479"
           "0g6yd8mm00y6vrfffsa4hxadx2s7d6hmfavl22k4wiq52grbm2wm")
   (source "react-tippy"
           "https://codeload.github.com/tvkhoa/react-tippy/tar.gz/b2e430ec9a112b313f5744aa879a6ef3d27e838e"
           "1fyjdcarpr52rb7c52rw4x4nrsci9yhk3kvn9p59g7m7wp73xdyb")
   (source "use-isomorphic-layout-effect"
           "https://codeload.github.com/Andarist/use-isomorphic-layout-effect/tar.gz/22f43ee56bbb8f0686acd870b546530af5cb8f5d"
           "05x6g95y5m17nxayxgynf9jv9wgna7s6syz41sl29y7jwaz7inm2")
   (source "sentry"
           "https://codeload.github.com/getsentry/sentry-javascript/tar.gz/6.19.7"
           "0aqa9kg4r9v6r0zhsyc4airkaar2i5vqn8frvkj5ikqzjzyj5cb2")
   (source "smooth"
           "https://codeload.github.com/pixijs/graphics-smooth/tar.gz/7101a7f3b44ef39ec5cfc9948cb82bf46a512988"
           "0wshs190f8wy61y4254p7x48c5nx3883824f5g1lpcv897fvvmpd")
   (source "posthog"
           "https://codeload.github.com/PostHog/posthog-js/tar.gz/b5a2383ded768d11ced238482956d9a969b2691f"
           "1gjbyd06scplmfqf9h69rxpi9zdpih3wgsyxakdkf9q1nkn87ppv")
   (source "pixi6"
           "https://codeload.github.com/pixijs/pixijs/tar.gz/v6.2.0"
           "173c649ycdymg8gh7phd1v585vnwj7q66am90652g9k4sdk1zd0y")
   (source "purify"
           "https://codeload.github.com/cure53/DOMPurify/tar.gz/2.4.0"
           "1vkrj8afmh8gx9rl4dackb3ml4yszvpicri590pa0dgnnw89mhz7")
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
   (source "base-ui"
           "https://codeload.github.com/mui/base-ui/tar.gz/ad7ecda5296b0295b41a51ecb01fce6204acd099"
           "17rs80gwmhgf43262fal4wbkjiwz2bzxfg21szrmanadnxs92bil")
   (source "date-fns"
           "https://codeload.github.com/date-fns/date-fns/tar.gz/v4.4.0"
           "1iqfkaymg426c4magm8wlz4jz71370z72619xyp0ajarq147a938")
   (source "dnd-core"
           "https://codeload.github.com/clauderic/dnd-kit/tar.gz/@dnd-kit/core@6.3.1"
           "0y16dxq0d6smz2l1pb5cj4vczk27vs4qr4ikxryc3lrzvq3q9pg4")
   (source "emoji"
           "https://codeload.github.com/missive/emoji-mart/tar.gz/v5.6.0"
           "1dqxy7ki8s54f9cycynkxbcg7rn43r8x9x5lqgnb6ixh5dd8yl4s")
   (source "floating"
           "https://codeload.github.com/floating-ui/floating-ui/tar.gz/b71723ddb5fee47c3f53ddb68cb3fb648eaca4cd"
           "0n5xyrdpk8ldciyzg88zs8dz07znqcnpg4f6xqfxdb9fi157caqj")
   (source "js-cookie"
           "https://codeload.github.com/js-cookie/js-cookie/tar.gz/248e685e20c7aa9553453f0084f14a62173462d2"
           "146h2g3i8viqlrmap2v9y2jgfyv9jap7flk47c9djfj5lcls2x2y")
   (source "preact"
           "https://codeload.github.com/preactjs/preact/tar.gz/10.6.4"
           "159d17la0222wam8izjnjq8vz25gg0bi5ggf28m7yvrc3n9gmnl8")
   (source "react-day-picker"
           "https://codeload.github.com/gpbl/react-day-picker/tar.gz/a5b0c43c0aec821d24d58ed7e274db54a9a38b11"
           "038z75xgig8xcvvl1aa6xb2b53mspgm90pyfkbcx8hkjw8bvz81d")
   (source "react-hook-form"
           "https://codeload.github.com/react-hook-form/react-hook-form/tar.gz/46b217e034dd92f7aa3cb3a478815556b416b299"
           "1gf8xdrl4hqcnaxb1rds2n53z43ndbx79m81j9byn9v4lbhzyj9d")
   (source "resolvers"
           "https://codeload.github.com/react-hook-form/resolvers/tar.gz/v5.4.0"
           "1yxr8766b7h39k3qyf9961yay8y65v34qpan7q8xx0c054zhpld5")
   (source "smithy-util-hex-encoding"
           "https://codeload.github.com/awslabs/smithy-typescript/tar.gz/6d015a4681600b57079a550f6789b75fb6e387ab"
           "1y6iyir8jm2z5jhhirqha4vi5hd3x3mpfkfnr9fz9l08p7zilhbl")
   (source "smithy-util-utf8"
           "https://codeload.github.com/awslabs/smithy-typescript/tar.gz/a53fe369122851e1566f28f8cf2d60a3727fbf20"
           "005vmriandkwjvk90am3gjpqwp3s3mqcl22pr3qkj4v843d92s2s")
   (source "sync-store"
           "https://codeload.github.com/facebook/react/tar.gz/1d34f91dfde6bba84d08b683aaba164c7194dacb"
           "1gn6m31wb34ambpmngyqfzkgva5vgy17s1lavjf7dbz45ynw4d7g")
   (source "tiny-pinyin"
           "https://codeload.github.com/creeperyang/pinyin/tar.gz/b1b274fad82d6a52f4d5eacd8d94a61c4eb55800"
           "0gy7bdfx3xmcnpf7r4jli0xq51fz6pwxzgb8fqibga3b8bshhxz6")
   (source "uuid"
           "https://codeload.github.com/uuidjs/uuid/tar.gz/7269a96c12a55a745bd4a7812c01cfd385ec6c46"
           "1xxl1s6x0q655j56dqq4b7j20angpr3grvy5b4vjzqj2cgpwzhh5")
   (source "virtuoso"
           "https://codeload.github.com/petyosi/react-virtuoso/tar.gz/39fdbb4fa563b91bf2f76efb4c9c721189e5d0e4"
           "10vzsa8gw8prcg74h6cp03y6drzf4dkafimgmalwl5wzw0yqm7sl")
   (source "yup"
           "https://codeload.github.com/jquense/yup/tar.gz/b413bf65ecdbea965a8e22060a16b5caa9b2c39b"
           "0mhbfcxzgkdaaf4sq6v6bk9fjpjbqd1kv32120524dg35d6969vs")
   (source "transition"
           "https://codeload.github.com/reactjs/react-transition-group/tar.gz/v4.4.5"
           "04fb11xbph3l9csp92q2qs2y0r53pc1n6rgqbwqi280xk1qbd65q")
   (source "colord"
           "https://codeload.github.com/omgovich/colord/tar.gz/5344fbf77b736f81cd33c21050021bc09bc9dd1d"
           "1xk7dk139fgz2adzpiyf4sbj4jmfw064dxikdr031wr3q0pa3gch")
   (source "react-textarea-autosize"
           "https://codeload.github.com/Andarist/react-textarea-autosize/tar.gz/ed1894cd8611d99fbea1c47adcf6ee522b1030fd"
           "0jkvyxiw9j8b85q0n6f58dnk5gd8ycl73qinqzdmj73h5cd86bim")
   (source "tiny-lru"
           "https://codeload.github.com/avoidwork/tiny-lru/tar.gz/5d78a9a6c0f1fd815a55eed8d312ccf3e2714ba4"
           "1wx80v62sgc54qqb6rnrx4xwrcq37l7vjdm39sv779ivsif25kmv")
   (source "use-isomorphic-layout-effect"
           "https://codeload.github.com/Andarist/use-isomorphic-layout-effect/tar.gz/711b17523cce55ec5ecb64500c8234fe8f8a046b"
           "1xrqfddv80lv0k6hh54r4rx00ak4ag1awiw8j09r8qdx4n83v1wk")
   (source "synapse"
           "https://codeload.github.com/ionic-team/synapse/tar.gz/609b3439d5d414fea2e0e475cbf43857e5a76f6e"
           "1vqfpaq45mwgqkm2055741dvn48j2ivbykfph53z4r96ak4n0vyb")
   (source "secure-storage"
           "https://codeload.github.com/aparajita/capacitor-secure-storage/tar.gz/e38779cf05c8e63972e3c6768e918e1de0bc72b9"
           "0q5d60kmqbdwj0cwmjw52ifkilzzm44b1ymchj366b6p88jblyy6")
   (source "sentry"
           "https://codeload.github.com/getsentry/sentry-javascript/tar.gz/10.51.0"
           "1f4gv1c899lhcpyikc7l5ykq62xiff4hs4m9xsi5sgrpk0s19rh6")
   (source "posthog"
           "https://codeload.github.com/PostHog/posthog-js/tar.gz/7a388ad41dca2959b77160d26f3665d798e4f3a7"
           "10gkpq4p42y5sd1yf43fx3wwd9f3sgrk47smn23w5f7gzhb514gd")
   (source "pixi8"
           "https://codeload.github.com/pixijs/pixijs/tar.gz/v8.18.1"
           "1y8dr8lzhzvqqvy9l0sr7rf18i31br6x9amcgl6rgy7fz1zy9q7n")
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
      #$@(if (eq? edition 'og)
             (list #~(compile "react-dom/server.browser" "--external:react"
                              "--external:scheduler" (alias "react-dom" "react-dom")))
             '())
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
          #$@(if (eq? edition 'og)
                 (list
                  #~(for-each
                     (lambda (format file)
                       (let ((dest (string-append "node_modules/@pixi-essentials/cull/lib/" file)))
                         (delete-file dest)
                         (invoke "esbuild" "assets/cull/packages/cull/src/index.ts"
                                 "--bundle" "--packages=external" "--target=es2018"
                                 (string-append "--format=" format)
                                 (string-append "--outfile=" dest))))
                     '("cjs" "esm") '("cull.js" "cull.es.js")))
                 '())
          (invoke "python3" #$(script "build-capacitor.py"))
          (invoke "python3" #$(script "build-renderer.py"))
          #$@(if (eq? edition 'db)
                 (list #~(invoke "python3" #$(script "build-db-renderer.py")
                                 #$(file-append sassc "/bin/sassc")))
                 '())
          (invoke "node" "--preserve-symlinks" "browser.cjs" #$(symbol->string edition)))
        ;; syncResourceFile installs the new bundles. Keep the other gulp
        ;; inputs (fonts, stylesheets, PDF.js, SQLite and Amplify) intact.
        (substitute* "gulpfile.js"
          (("^[ ]*'node_modules/[^']+\\.js',") "")))))
