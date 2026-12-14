(define-module (roquix packages logseq distributions)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix build-system gnu)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module ((gnu packages python) #:select (python))
  #:use-module ((roquix packages node-xyz) #:select (esbuild-0.28.2))
  #:use-module ((roquix packages typescript) #:select (typescript-5))
  #:use-module (roquix packages npm-origins)
  #:export (desktop-distributions install-distributions))

;; Use the release's gitHead or the package tag for proxy-agents. When
;; the locked npm archive itself contains the TypeScript sources (including
;; complete sourcesContent in maps), no separate revision is needed.
;; Use the published file list to select inputs without executing its JS.
(define builder
  (local-file (canonicalize-path
               (search-path %load-path "roquix/packages/logseq/build-distribution.py"))))

(define* (library module release repository revision hash archive
                  #:key (directory ".") (location module) (license license:expat))
  (let ((id (string-map (lambda (c) (if (char=? c #\/) #\- c))
                        (string-trim module #\@))))
    (cons location
          (package
            (name (string-append "node-" id))
            (version release)
            (source
             (if revision
                 (origin
                   (method url-fetch)
                   (uri (string-append "https://codeload.github.com/" repository
                                       "/tar.gz/" revision))
                   (file-name (string-append id "-" release ".tar.gz"))
                   (sha256 (base32 hash)))
                 archive))
            (build-system gnu-build-system)
            (native-inputs (list python typescript-5 esbuild-0.28.2))
            (arguments
             (list #:tests? #f ; Exercise the installed consumers in logseq-desktop.sh.
                   #:phases
                   #~(modify-phases %standard-phases
                       (delete 'configure)
                       (delete 'install)
                       (replace 'build
                         (lambda _
                           (with-directory-excursion #$directory
                             (mkdir ".npm")
                             (invoke "tar" "xf" #$archive "--strip-components=1" "-C" ".npm")
                             (invoke "python3" #$builder #$module #$output)))))))
            (home-page (string-append "https://github.com/" repository))
            (synopsis (string-append "Node distribution of " module))
            (description (string-append "This package builds the JavaScript entry points of "
                                        module " for use with its npm manifest."))
            (license license)))))

(define common-libraries
  (list
   (library "smart-buffer" "4.2.0" "JoshGlazebrook/smart-buffer"
            "2ce01c95312343325997b19e52daa166dc227930"
            "0jwqapgqhrxn4yp1dg2h1ss5dn3czidg592ks6p82dfy60mh7vvh"
            npm-smart-buffer@4.2.0)
   (library "abort-controller" "3.0.0" "mysticatea/abort-controller"
            "a935d38e09eb95d6b633a8c42fcceec9969e7b05"
            "1ql5c38i3rj0pw9a70qb54b2d83akyrqqhwhwajzba7100k6n8fr"
            npm-abort-controller@3.0.0)
   (library "dequal" "2.0.3" "lukeed/dequal"
            "37d4f27de03fa6264e406cd03288cec8255fca4c"
            "0r2rk2b3yf0ydvj5qwh90b6bccljjqsagwmadw3p6554z1i28lfx"
            npm-dequal@2.0.3)
   (library "event-target-shim" "5.0.1" "mysticatea/event-target-shim"
            "410bad2ce333e7eeaafbc6acae0679aa685281c9"
            "0fgfjxx4lfhz4xsxdchvgz0ggkyy8gaxp2pg0n8xdnbmgxyp99qq"
            npm-event-target-shim@5.0.1)
   (library "ret" "0.5.0" "fent/ret.js"
            "90a77fcb4e3869bc45b61d332b852948b5982637"
            "0dqrxba47ljxmk5x7p8fjz8my66r355hc933i4qh9wvpi6m229lz"
            npm-ret@0.5.0)
   (library "toad-cache" "3.7.0" "kibertoad/toad-cache"
            "6f983ce5592c6da5ec961412f8dcf864a78808c3"
            "1j2yaq2aq28dh2b1bail983mnba5pzla93gin6qzd9jvm9jpy3n4"
            npm-toad-cache@3.7.0)))

(define db-libraries
  (list
   (library "builder-util-runtime" "9.5.1" "electron-userland/electron-builder" #f #f
            npm-builder-util-runtime@9.5.1)
   (library "electron-updater" "6.8.3" "electron-userland/electron-builder" #f #f
            npm-electron-updater@6.8.3)
   (library "zod" "4.3.6" "colinhacks/zod" #f #f
            npm-zod@4.3.6)
   (library "lazy-val" "1.0.5" "develar/lazy-val"
            "b69ad4119f1b19bdab13c61ee2fcc88d46b89071"
            "189jz1c0k5ink6z8pmlnypcx99lfjs3i1nv8405y4q28y075g83l"
            npm-lazy-val@1.0.5)
   (library "socks" "2.8.7" "JoshGlazebrook/socks"
            "83435e05530c731ddffb7695b8a14d75925dc86a"
            "171sr53q0a9lkwj3z2g6wz25fad42idlsjg9c17nykrym5gq98lv"
            npm-socks@2.8.7)
   (library "@hono/node-server" "1.19.14" "honojs/node-server"
            "b5e63a366d9b0ef62ac65fcafd7f69b383b03ff5"
            "18yzhg7wf7a71ahhvwcwkrzn1n2vif7aims61bhbmkaccq0ba5wj"
            npm-@hono/node-server@1.19.14)
   (library "@modelcontextprotocol/sdk" "1.29.0" "modelcontextprotocol/typescript-sdk"
            "e12cbd7078db388152f6e839abdbe09ba01f3f32"
            "14bcxyn0pa232raym0p3fn8a6gvx03y7a2jzqhlrbpdvaq12khn1"
            npm-@modelcontextprotocol/sdk@1.29.0)
   (library "agent-base" "7.1.4" "TooTallNate/proxy-agents"
            "agent-base@7.1.4"
            "020wnbi3g58zjknqj7wbpw99xhw333yhpnlc2dnl0z6ch13ds4im"
            npm-agent-base@7.1.4 #:directory "packages/agent-base")
   (library "cookie" "1.1.1" "jshttp/cookie"
            "1b89eec4e33256ac31962f4c0d6e711fff478803"
            "0rnrpvh5n2v31nwbp9vb4zx0jayh4xiqx6p1w9ifdk7s1iy0zja1"
            npm-cookie@1.1.1 #:location "light-my-request/node_modules/cookie")
   (library "express-rate-limit" "8.3.2" "express-rate-limit/express-rate-limit"
            "c4dbb42c1b4891056545e30a9187a64c8bfeb8bc"
            "1mjs4j5bnjk1pmh20w6d9y1n8s9yf6qxzrrw2l0y20r6gx8qj3zx"
            npm-express-rate-limit@8.3.2)
   (library "hono" "4.13.16" "honojs/hono"
            "c91b60a251186fb024557c6d55a11d8e388f179c"
            "0l4z8mhnw7pghpx0myns5qcq66bcyy5845aqmgmyrb7xdbigffxc"
            npm-hono@4.13.16)
   (library "https-proxy-agent" "7.0.6" "TooTallNate/proxy-agents"
            "https-proxy-agent@7.0.6"
            "03bsm1hzyznmf9n2cl07gdp41mv4kmi0qbhbgsx1c734ndkqinsp"
            npm-https-proxy-agent@7.0.6 #:directory "packages/https-proxy-agent")
   (library "jose" "6.2.2" "panva/jose"
            "9c8658647f1b9c3fe4d7d15812ddc51fedbf2416"
            "04gd42p2cyd3gyd80qq95qwigv6i69fca9y7pfz09lx4ngb2p49l"
            npm-jose@6.2.2)
   (library "map-age-cleaner" "0.1.3" "SamVerschueren/map-age-cleaner"
            "4583ef67c78be004e80ad9b67bf43c770ff810b2"
            "0qaafjwsb8m3rxymgg1zyzqr834gfvr7klwshaqxqqvd32rjd2rf"
            npm-map-age-cleaner@0.1.3)
   (library "path-to-regexp" "8.4.2" "pillarjs/path-to-regexp"
            "cbf30259e6d34d6135f9e7dbaa3371e7188f9936"
            "0vykzn361yhkad0cfr55nbvb7mk4hyaj9vgpwfzp98jz7ggy6yhp"
            npm-path-to-regexp@8.4.2)
   (library "pkce-challenge" "5.0.1" "crouchcd/pkce-challenge"
            "8fd25041ba12d914e6758cb635915951aee7cac0"
            "1ns212yjlvjdgfk8xl8qlbfnp5jn777lwm3ikzhmjfb4i8advsic"
            npm-pkce-challenge@5.0.1)
   (library "socks-proxy-agent" "8.0.5" "TooTallNate/proxy-agents"
            "socks-proxy-agent@8.0.5"
            "0p6j0h6p06jfbdkcwnwx1zisd0cqb78yfi8fjz2f5kq3mn1jk734"
            npm-socks-proxy-agent@8.0.5 #:directory "packages/socks-proxy-agent")
   (library "tiny-pinyin" "1.3.2" "creeperyang/pinyin"
            "b1b274fad82d6a52f4d5eacd8d94a61c4eb55800"
            "0gy7bdfx3xmcnpf7r4jli0xq51fz6pwxzgb8fqibga3b8bshhxz6"
            npm-tiny-pinyin@1.3.2)
   (library "zod-to-json-schema" "3.25.2" "StefanTerdell/zod-to-json-schema"
            "a001370dee3fae444371d41355a7bdc5477c519d"
            "1cn8npjpwsrxk71rrr65vbnn1h8c4bpyxm6h5rzf748fvy2gychc"
            npm-zod-to-json-schema@3.25.2 #:license license:isc)))

(define og-libraries
  (list
   (library "node-fetch" "2.6.7" "bitinn/node-fetch"
            "1ef4b560a17e644a02a3bfdea7631ffeee578b35"
            "0sgnpcc4vm9cqs2rnfw6wcjcrvcmk3b85lp443nbqms5q2xg2si7"
            npm-node-fetch@2.6.7)
   (library "boolean" "3.2.0" "thenativeweb/boolean" #f #f
            npm-boolean@3.2.0)
   (library "es6-error" "4.1.1" "bjyoungblood/es6-error"
            "5b553293429bac6b15d8caeab8a4174faeb38fa0"
            "1r4ci1703dm2fhpznxh0cpcim6x5mrrwmmz63z369mwxfjanf0gy"
            npm-es6-error@4.1.1)
   (library "dugite" "2.7.1" "desktop/dugite"
            "de9021f4e5a89998269e4df5ce74fdafd30da154"
            "1bcqbg0g8mw558qc4hs70j67h0gy3g53bns7davniv9wvy89d1r6"
            npm-dugite@2.7.1)
   (library "socks" "2.8.4" "JoshGlazebrook/socks"
            "f047ee4a55c427d925849e355c8fbd0820fd855f"
            "1ba8pa9dkb8b2gp1sf168lwik1a484k5wf8l27csipzdwgcn9h3g"
            npm-socks@2.8.4)
   (library "@electron/get" "2.0.3" "electron/get"
            "32211d4303a413ebe8dce3000266ec768d72b49e"
            "1fvfx55zjc222fwjdbq1r2qcbc772q4r0dp85zzrqq0qhr1bpx35"
            npm-@electron/get@2.0.3)
   (library "@sindresorhus/is" "4.6.0" "sindresorhus/is"
            "65ea91297ede74046b19a65c434411a39c16dacd"
            "0x8kr7v2vvmrilymja4i9j9wb6raz7qsbmcga11y96rs9l0l6iwf"
            npm-@sindresorhus/is@4.6.0)
   (library "@szmarczak/http-timer" "4.0.6" "szmarczak/http-timer"
            "a44ca1a3ebe5440211b0142f796760bb17aeee30"
            "0w00bbm8vpxi75jpqfbjam5di5ngbsblrdmcfbcfflpwn6m4nidk"
            npm-@szmarczak/http-timer@4.0.6)
   (library "agent-base" "7.1.3" "TooTallNate/proxy-agents"
            "agent-base@7.1.3"
            "04ngfknf445slsrvsd2idj666z6yfahgazklkdjf6grag454n67v"
            npm-agent-base@7.1.3 #:directory "packages/agent-base")
   (library "cookie" "1.0.2" "jshttp/cookie"
            "e739f419e56442b754e4fea6dbcf98c1c8d00dda"
            "0qsn53kxlalgb3h5l5s8qdz5yp2vzbsnnyrhjngbvkwd1xav2l0k"
            npm-cookie@1.0.2)
   (library "defer-to-connect" "2.0.1" "szmarczak/defer-to-connect"
            "d808957298521b7bb142a3e45f1c13016b26c762"
            "0ga60lbfrnqqzbrd5ja2vm2k9rx85px019pdsz26ij3cx29fajvf"
            npm-defer-to-connect@2.0.1)
   (library "github-url-to-object" "4.0.6" "zeke/github-url-to-object"
            "1d041780e2f41b9b0239d5a498072839daaf78c7"
            "1xvpkz1fjvrxn56za3rggjdvy2z5lmkhg3a3wicak6l4shnc7y24"
            npm-github-url-to-object@4.0.6)
   (library "got" "11.8.6" "sindresorhus/got"
            "63891d1a9c33f03eac328a14d471e2522b4c33b7"
            "17m8xcg2mvj8pyzpkkcv12gnncvr2gr02j1x32zndgqqvz7f9iax"
            npm-got@11.8.6)
   (library "https-proxy-agent" "7.0.2" "TooTallNate/proxy-agents"
            "https-proxy-agent@7.0.2"
            "1m0dcavjqll7m9psv8x936pf9931kbh582m3i6lpnky8k2p04vr2"
            npm-https-proxy-agent@7.0.2 #:directory "packages/https-proxy-agent")
   (library "socks-proxy-agent" "8.0.2" "TooTallNate/proxy-agents"
            "socks-proxy-agent@8.0.2"
            "06dh001g4pha59dzw2y0wdnj7g75w8mi462ckp0bjldn46xcr7xr"
            npm-socks-proxy-agent@8.0.2 #:directory "packages/socks-proxy-agent")))

(define (desktop-distributions edition)
  (append common-libraries (if (eq? edition 'og) og-libraries db-libraries)))

(define (install-distributions edition)
  (let ((entries (desktop-distributions edition)))
    #~(for-each
       (lambda (name files)
         (with-directory-excursion (string-append "node_modules/" name)
           ;; Preserve declarations and package.json files specifying module types.
           (when (file-exists? "dist")
             (for-each delete-file (find-files "dist" "[.]([cm]?js|map)$")))
           (for-each
            (lambda (file)
              (let ((target (substring file (1+ (string-length files)))))
                (mkdir-p (dirname target))
                (copy-file file target)))
            (find-files files "[.][cm]?js$"))))
       '#$(map car entries) (list #$@(map cdr entries)))))
