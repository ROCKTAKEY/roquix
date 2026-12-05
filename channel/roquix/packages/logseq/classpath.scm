(define-module (roquix packages logseq classpath)
  #:use-module (roquix build-system node)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (gnu packages base)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages java)
  #:use-module (gnu packages protobuf)
  #:use-module (gnu packages python)
  #:use-module (guix gexp)
  #:use-module (guix modules)
  #:use-module (guix download)
  #:use-module (guix packages))

(define jna-jar
  (file-append java-native-access-5.14.0
                       "/lib/m2/net/java/dev/jna/jna-jpms/5.14.0/jna-jpms-5.14.0.jar"))

(define slf4j-jar
  (file-append java-slf4j-api "/lib/m2/org/slf4j/slf4j-api/1.7.25/slf4j-api-1.7.25.jar"))

(define (classpath-entry url hash . options)
  (let ((source (origin
                  (method url-fetch)
                  (uri url)
                  (sha256 (base32 hash)))))
    (if (null? options)
        source
        (computed-file
         (string-append (basename url "-sources.jar") ".jar")
         (with-imported-modules (source-module-closure '((guix build utils)))
           #~(begin
               (use-modules (guix build utils))
               (define jar (string-append #$icedtea-8:jdk "/bin/jar"))
               (mkdir "sources")
               (chdir "sources")
               (invoke jar "xf" #$source)
               (apply invoke (string-append #$icedtea-8:jdk "/bin/javac")
                      "-encoding" "UTF-8" "-cp"
                      #$(cond ((and (eq? (car options) 'compile) (pair? (cdr options)))
                              #~(string-join (list #$@(cdr options)) ":"))
                             ((member 'watcher options)
                              #~(string-append #$jna-jar ":" #$slf4j-jar))
                             ((member 'jsr305 options)
                            #~(string-join (find-files #$java-jsr305 "\\.jar$") ":"))
                            (else #~(string-append #$icedtea-8:jdk "/lib/tools.jar")))
                      "-d" "." (find-files "." "\\.java$"))
               (for-each delete-file (find-files "." "\\.java$"))
               #$(if (member 'clojure options)
                     #~(call-with-output-file "clojure/version.properties"
                         (lambda (port) (display "version=1.11.1\n" port)))
                     #~#t)
               (invoke jar "cf" #$output ".")))))))

(define json-simple-jar
  (classpath-entry
   "https://repo.maven.apache.org/maven2/com/googlecode/json-simple/json-simple/1.1.1/json-simple-1.1.1-sources.jar"
   "1mi4rrb4m5zmqf26mbwsxlyxagam5anrb515v9mc0kdnmq10x5i6" 'compile))

(define javassist-jar
  (classpath-entry
   "https://repo.maven.apache.org/maven2/org/javassist/javassist/3.18.1-GA/javassist-3.18.1-GA-sources.jar"
   "0shbi06y3rgr81gfjgg798790zcyvnwy45p10q1sm77bjy94p5w6" 'compile))

(define jackson-core-jar
  (classpath-entry
   "https://repo.maven.apache.org/maven2/com/fasterxml/jackson/core/jackson-core/2.8.7/jackson-core-2.8.7-sources.jar"
   "034crlmcsn1rsrl6accdzw2vlwll0wkfkkrc3kkgkh4qrpw37vn3" 'compile))

(define msgpack-jar
  (classpath-entry
   "https://repo.maven.apache.org/maven2/org/msgpack/msgpack/0.6.12/msgpack-0.6.12-sources.jar"
   "1sbwiqsv6z0ybk1ssjyy1piad9md9x6h7faal21lgv053hv0jw28" 'compile json-simple-jar javassist-jar))

(define transit-java-jar
  (classpath-entry
   "https://repo.maven.apache.org/maven2/com/cognitect/transit-java/1.0.362/transit-java-1.0.362-sources.jar"
   "03vqch991wncymhcf1cg1lkzkdrgwp48xqfr1na7kc1k5l6ns0fq" 'compile jackson-core-jar msgpack-jar))

(define clojure-jar
  (classpath-entry "https://repo.maven.apache.org/maven2/org/clojure/clojure/1.11.1/clojure-1.11.1-sources.jar"
                   "071b4b3kvgmfg4aj5j2s4lgvqsz2ij05b0h14awxlv90xnqsab50" 'clojure))

(define directory-watcher-jar
  (classpath-entry "https://repo.maven.apache.org/maven2/io/methvin/directory-watcher/0.15.1/directory-watcher-0.15.1-sources.jar"
                   "18lvq7pxp00va92bf270z3rns40sg6crllv2yjpigkvd39b1rm2m" 'watcher))

(define closure-compiler-jar
  (let ((upstream (origin
                    (method url-fetch)
                    (uri "https://codeload.github.com/google/closure-compiler/tar.gz/refs/tags/v20220502")
                    (file-name "closure-compiler-v20220502.tar.gz")
                    (sha256 (base32 "1y4q4b871d7nvi5dlmk8hxpvvshj9g9d8w5id9mv1cz6gkgwkdpd"))))
        (sources (list
       (classpath-entry "https://repo.maven.apache.org/maven2/com/google/javascript/closure-compiler-unshaded/v20220502/closure-compiler-unshaded-v20220502-sources.jar"
                        "15fnwh8ivszfiklx4i72alxn7as59500bhp7i8z4fs1a0570xj33")
       (classpath-entry "https://repo.maven.apache.org/maven2/com/google/re2j/re2j/1.3/re2j-1.3-sources.jar"
                        "0w146jy69a9ri38m05vf5lqq80h9avi3iw4i4jfsfvic2dxz7cw4")
       (classpath-entry "https://repo.maven.apache.org/maven2/com/google/protobuf/protobuf-java/3.21.9/protobuf-java-3.21.9-sources.jar"
                        "14p61m2y77awsk807ssajqyzr3azhyq5chfk8ldijndwpnsph8wz")
       (classpath-entry "https://repo.maven.apache.org/maven2/com/google/auto/value/auto-value-annotations/1.6/auto-value-annotations-1.6-sources.jar"
                        "0y31f1b4wdwn0809wb5l9zj8i58n74hqqmj8w07r5678ihzpy4l3")
       (classpath-entry "https://repo.maven.apache.org/maven2/args4j/args4j/2.33/args4j-2.33-sources.jar"
                        "013jf3fs91zysw9f202dk4g3a4nvspmwdx2jr60jv6pwqrxs6dx3")
       (classpath-entry "https://repo.maven.apache.org/maven2/com/google/code/gson/gson/2.7/gson-2.7-sources.jar"
                        "0x0d1zdw56ap3qjh3826w1bla6klc20kafxab1ia5w1nv7aj0cid")
       (classpath-entry "https://repo.maven.apache.org/maven2/com/google/errorprone/error_prone_annotations/2.3.2/error_prone_annotations-2.3.2-sources.jar"
                        "0ba0y6a6j4fmghgr4aqxm1wh9l6gny9021cc4abp19l22pnqirkw")
       (classpath-entry "https://repo.maven.apache.org/maven2/javax/annotation/javax.annotation-api/1.3.2/javax.annotation-api-1.3.2-sources.jar"
                        "15bvjk140gdxvsi7zlqsgs5wbcnpiamrs13f7dpad10d5vjp328j"))))
    (computed-file "closure-compiler-unshaded-v20220502.jar"
      (with-imported-modules (source-module-closure '((guix build utils)))
        #~(begin
            (use-modules (guix build utils))
            (invoke #$(file-append python "/bin/python3")
                    #$(local-file (canonicalize-path (search-path %load-path "roquix/packages/logseq/build-closure.py")))
                    #$output #$upstream #$openjdk25:jdk #$(file-append protobuf "/bin/protoc")
                    (string-join
                     (append (find-files #$java-guava "\\.jar$")
                             (find-files #$java-guava-futures-failureaccess "\\.jar$")
                             (find-files #$java-jsr305 "\\.jar$")
                             (find-files #$ant "^ant\\.jar$")) ":")
                    #$@sources))))))

(define (clojure-project-jar name repo revision hash java-dir clojure-dir . dependencies)
  (let ((source (origin
                  (method url-fetch)
                  (uri (string-append "https://codeload.github.com/" repo "/tar.gz/" revision))
                  (file-name (string-append name ".tar.gz"))
                  (sha256 (base32 hash)))))
    (computed-file
     (string-append name ".jar")
     (with-imported-modules (source-module-closure '((guix build utils)))
       #~(begin
           (use-modules (guix build utils))
           (setenv "PATH" (string-append #$gzip "/bin"))
           (invoke #$(file-append tar "/bin/tar") "xf" #$source "--strip-components=1")
           #$(if clojure-dir
                 #~(copy-recursively #$clojure-dir "classes")
                 #~(mkdir "classes"))
           (apply invoke (string-append #$openjdk25:jdk "/bin/javac")
                  "--release" "11" "-encoding" "UTF-8" "-cp" (string-join (list #$clojure-jar #$@dependencies) ":")
                  "-d" "classes"
                  (find-files #$java-dir "\\.java$"))
           (invoke (string-append #$icedtea-8:jdk "/bin/jar")
                   "cf" #$output "-C" "classes" "."))))))

;; Classpath order resolved from the :cljs alias in Logseq 0.10.15.
(define shadow-bootstrap-classpath
  (map (lambda (entry)
         (if (pair? entry) (apply classpath-entry entry) entry))
       `(
         ("https://repo.clojars.org/binaryage/devtools/1.0.5/devtools-1.0.5.jar"
          "1x5ri48x7jhzilc7837apcxpmqwr2nwzf66hndwj3r09cr5glag6")
         ("https://repo.clojars.org/borkdude/rewrite-edn/0.4.7/rewrite-edn-0.4.7.jar"
          "083g142h87whirnq5nbckzk30i1wd4hby47j1rwnx4ig57vawscb")
         ("https://repo.clojars.org/camel-snake-kebab/camel-snake-kebab/0.4.2/camel-snake-kebab-0.4.2.jar"
          "1fvnh6lpkbzgfk69r3wp0ny7yfzvjqg3dz2h1winj6ir71b73f57")
         ("https://repo.clojars.org/cljs-bean/cljs-bean/1.5.0/cljs-bean-1.5.0.jar"
          "1yqsd1rjr3nph7jvm7x495mfcc7pd14h86bsrpv5vhgrd8i05yka")
         ("https://repo.clojars.org/cljs-drag-n-drop/cljs-drag-n-drop/0.1.0/cljs-drag-n-drop-0.1.0.jar"
          "0pjq9cn3ijlh7zq6hn009sipgpmsjsi3d4b1qv0p4qazc163x66q")
         ("https://repo.clojars.org/cljs-http/cljs-http/0.1.46/cljs-http-0.1.46.jar"
          "14vv6l57b380kkxgcaig38r57h4pf0kqy0znh9n566xadh8xsr3m")
         ("https://repo.clojars.org/com/lambdaisland/glogi/1.1.144/glogi-1.1.144.jar"
          "19db4cj9n6hx57ppgwi22pzmfxhwngd5adb17iilp5gjslgqqvn9")
         ("https://repo.clojars.org/datascript/datascript/1.5.3/datascript-1.5.3.jar"
          "11xv2d45wcfv81pga8z38bxi1c6w0c2j3nqlp6yr6fk08ci349w1")
         ("https://repo.clojars.org/datascript-transit/datascript-transit/0.3.0/datascript-transit-0.3.0.jar"
          "1qn0ln4p2dphgn2kyzgnjirarhvajhqlf8p4yrxr3rx69ycdzj5q")
         ("https://repo.clojars.org/expound/expound/0.8.6/expound-0.8.6.jar"
          "1s62scs3bldcv5x2b2ckwgcxcsh26s0s0y2a32flq8hk0r9mkixx")
         ("https://repo.clojars.org/fipp/fipp/0.6.26/fipp-0.6.26.jar"
          "10vjhnb9g9yzcgjsi1gi394nspvyki0l2m4dhd6dgbsmrrn6kjzp")
         ("https://repo.clojars.org/funcool/promesa/4.0.2/promesa-4.0.2.jar"
          "1sq6i8njmil5j3q7vm179y98dri0wvgi2rq2capf3ib3y1pphhmn")
         ("https://repo.clojars.org/hiccups/hiccups/0.3.0/hiccups-0.3.0.jar"
          "097zvl9qkkawlxpz1bx1nqpcq66ldv53461rz6051sfy9p2p1j9p")
         ("https://repo.clojars.org/instaparse/instaparse/1.4.10/instaparse-1.4.10.jar"
          "0j2ys6qnm4jc06gfkk3rj2cyniv3gxksas4idhvjgwyj1642blx1")
         ("https://repo.clojars.org/medley/medley/1.4.0/medley-1.4.0.jar"
          "0mgkjva9gfac89bqfll8c0vamldznzp9nh3xwycnpd6wpdli3wjc")
         ("https://repo.clojars.org/metosin/malli/0.10.0/malli-0.10.0.jar"
          "1ngaww8lmhwq0fpzfj4ssakyyg3014dyw4zp68fd46rxxrg4gpcz")
         ("https://repo.clojars.org/metosin/reitit-frontend/0.3.10/reitit-frontend-0.3.10.jar"
          "0w5m942q9qavr3ad7w2k9hlv49cnnkzd3k6kq788y7zr2j1s4fy0")
         ("https://repo.clojars.org/org/babashka/sci/0.3.2/sci-0.3.2.jar"
          "0am2s88jdnyffm8gww09f7mfb4lcs8hxbmakslgl7hdi2668p233")
         ("https://repo.clojars.org/org/clj-commons/hickory/0.7.3/hickory-0.7.3.jar"
          "0pdz87iji0akfxcdpkiqmg68apfpqg69sk81inr9is57hn252s1v")
         ("https://repo.clojars.org/org/clojars/knubie/cljs-run-test/1.0.1/cljs-run-test-1.0.1.jar"
          "0yvhx6k7j5m3iwy789npvzm0d84bnprss318b1mw2pzwilmfdvwb")
         ("https://repo.clojars.org/org/clojars/mmb90/cljs-cache/0.1.4/cljs-cache-0.1.4.jar"
          "1rc8gp7h30vdd48h57r3kcbdhdv6ik396cn3zd1vjqan8v00ack7")
         ,clojure-jar
         ("https://repo.maven.apache.org/maven2/org/clojure/clojurescript/1.11.54/clojurescript-1.11.54-sources.jar"
          "0gs7g7w51fblimg48xkgi4wc3fl77y56dfx85a3l7ji27fc6699c")
         ("https://repo.maven.apache.org/maven2/org/clojure/core.async/1.6.673/core.async-1.6.673.jar"
          "0ylhbw2d29fx7ni11230lyqwx8xx7wswh4dm8ks02m67i0cdv08n")
         ("https://repo.maven.apache.org/maven2/org/clojure/core.match/1.0.0/core.match-1.0.0.jar"
          "133qmc2pqg6107lc4krjjdy7jb7pz9phna4l4y3bsq2pfp488xf7")
         ("https://repo.maven.apache.org/maven2/org/clojure/tools.namespace/0.2.11/tools.namespace-0.2.11.jar"
          "1bmdv2p581mw436s69zdyz0pdwn4czh7s59dfyqgbv8l0vkhnpqc")
         ("https://repo.clojars.org/prismatic/dommy/1.1.0/dommy-1.1.0.jar"
          "156jxdxdgnyn7s5svv8pm1icjhssc5spwxqsa4rw3k3wh487zp3h")
         ("https://repo.clojars.org/rum/rum/0.12.9/rum-0.12.9.jar"
          "1gvyy3yyw2099hn266xrf3nnh6f1kb2djlk1va99m8nipydvnmnl")
         ,(clojure-project-jar "shadow-cljs-2.19.0" "thheller/shadow-cljs"
                               "8e7a7960e98c298e617ad7f6a62480a4564b1fc4"
                               "1mhyrvy17bp4zhc5pggnlcgq9x9pxp78wfkrjranpsx1ayhd50sq"
                               "src/main" "src/main" closure-compiler-jar directory-watcher-jar jna-jar)
         ("https://repo.clojars.org/tongue/tongue/0.4.4/tongue-0.4.4.jar"
          "0mwhsr42v2ygyvfhd33x95rpmihva01v549gnjj6w2kxs3c9x4v0")
         ("https://repo.clojars.org/rewrite-clj/rewrite-clj/1.1.47/rewrite-clj-1.1.47.jar"
          "0ppbi32v6hky5w9r9jdv50viffjk9i30fnnssp0cx30xq9l3b97z")
         ,(clojure-project-jar "nrepl-1.0.0" "nrepl/nrepl" "1.0.0"
                               "1ilrgpa5ain0w51sld81xln86j5sj773nxb33vprbx49j6cx2mgj"
                               "src/java" "src/clojure")
         ("https://repo.clojars.org/noencore/noencore/0.3.4/noencore-0.3.4.jar"
          "1l6w25w7zjq0rzpcw6j73pq43psjlli9qdz2sa63yfizxnihym8s")
         ,(clojure-project-jar "persistent-sorted-set-0.3.0" "tonsky/persistent-sorted-set"
                               "461df327165750f2e86a73f6eec000691e7c8883"
                               "14ylqivka4rllb9g1lgq4w0wqdqcjww2936ssvdzl9yn806x9kwi"
                               "src-java" "src-clojure")
         ("https://repo.maven.apache.org/maven2/org/clojure/core.rrb-vector/0.1.2/core.rrb-vector-0.1.2.jar"
          "13hkx1285f2imqlj6wbgyxki2yg8rmfr49iq1zijxm1cgfx8xyai")
         ("https://repo.clojars.org/borkdude/dynaload/0.3.5/dynaload-0.3.5.jar"
          "0k62m1f29xfh3cp67w7kcvkp5aj35simi8kf95ycvkmgp76w11q8")
         ("https://repo.clojars.org/borkdude/edamame/1.0.0/edamame-1.0.0.jar"
          "0a088jdrxld4mcnqh6ww3sfrvyjrcm9r4gqrvnk06vmw3104kfrb")
         ("https://repo.clojars.org/mvxcvi/arrangement/2.0.0/arrangement-2.0.0.jar"
          "1pcamizz3ng67qjb0nksd6h5hkn6ag7wkmsnzr3v20r1b1jw7hy0")
         ("https://repo.maven.apache.org/maven2/org/clojure/test.check/1.1.1/test.check-1.1.1.jar"
          "0y2hpkj7zl4yrpsl35ifpdaja5c72b8fpjcnmdgmld9c7cb1hlcl")
         ,(clojure-project-jar "reitit-core-0.3.10" "metosin/reitit"
                               "c23f591283883bcebae482e723aa34284cfd048c"
                               "1xci63zkhpc4yqrj0yi3jz466z9xgc4azljgmbqvb2763a86lcl2"
                               "modules/reitit-core/java-src" "modules/reitit-core/src")
         ,(clojure-project-jar "sci.impl.reflector-0.0.1" "babashka/sci"
                               "1037a2e9948b6a9a7a573f9b20dac3971eebd1ed"
                               "0ykq054iakyj9fw0xqfjj9mihcaxlr6z3fn87jfhk75agzh9n0l4"
                               "reflector/src-java8" #f)
         ("https://repo.maven.apache.org/maven2/org/jsoup/jsoup/1.15.2/jsoup-1.15.2-sources.jar"
          "0glc5mrjphdjc4v15lxdqxysdm0zw25b4wqh5hkmv9yglzbh01qi" jsr305)
         ("https://repo.clojars.org/quoin/quoin/0.1.2/quoin-0.1.2.jar"
          "0b5rc1cmbgg8qpl80jyvh0ldgs7dv86c0qxixazdnz05limmnpb5")
         ("https://repo.clojars.org/adzerk/boot-test/1.1.2/boot-test-1.1.2.jar"
          "1535vrcm85ln3nxfgshha56v3finz9kn9xs5yrzc8x0lb2nw2mal")
         ("https://repo.clojars.org/crisptrutski/boot-cljs-test/0.2.2-SNAPSHOT/boot-cljs-test-0.2.2-20160402.204547-3.jar"
          "0bx3pvhlw4pahfw2ra61nyv4a01jc954ly32mrjpv9jvl3z0830n")
         ("https://repo.clojars.org/tailrecursion/cljs-priority-map/1.2.1/cljs-priority-map-1.2.1.jar"
          "0bc2xrggcyndi56cjwlwz5kb4sbx3yq3rxklayhybg7z96b3953z")
         ("https://repo.maven.apache.org/maven2/org/clojure/core.specs.alpha/0.2.62/core.specs.alpha-0.2.62.jar"
          "1j6bsr1blcps3gw18d0jx538rg41jr1l7r37hlamrr5vf30aivh6")
         ("https://repo.maven.apache.org/maven2/org/clojure/spec.alpha/0.3.218/spec.alpha-0.3.218-sources.jar"
          "1cw236xpch4aw0vs1s0srr9wivmmz3knl8kd0m8jr9hc6iwc7nxp")
         ,transit-java-jar
         ,closure-compiler-jar
         ("https://repo.maven.apache.org/maven2/org/clojure/google-closure-library/0.0-20211011-0726fdeb/google-closure-library-0.0-20211011-0726fdeb.jar"
          "1qk4n43y3g9947cd1q00ha83qb27j5xijpn0ip8r7a971x5wacra")
         ("https://repo.maven.apache.org/maven2/org/clojure/tools.reader/1.3.6/tools.reader-1.3.6.jar"
          "1q5q7fmshybvp55f6qys8i5sbzfaix5v9f9b55dkbhv55hgv7l8i")
         ("https://repo.maven.apache.org/maven2/org/clojure/tools.analyzer.jvm/1.2.2/tools.analyzer.jvm-1.2.2.jar"
          "0phfs1z1scvdi00348zjh223xncmgrkmlrnbca4dh7lk701gy34i")
         ("https://repo.clojars.org/cljsjs/react/16.8.6-0/react-16.8.6-0.jar"
          "0hr7cbmha6704n4q08y4k5knngygdvxkmjjqh138zwi8gz486xmr")
         ("https://repo.clojars.org/cljsjs/react-dom/16.8.6-0/react-dom-16.8.6-0.jar"
          "15ljabqpmqc0vzm61fv0z97y7q0bm0b9wzax55rbdwrzlpz715bv")
         ("https://repo.clojars.org/cider/piggieback/0.5.3/piggieback-0.5.3.jar"
          "04zdbil1l129zfwgmighj8i48m1spnh073dsl25ghd5gs820z2sr")
         ("https://repo.clojars.org/com/bhauman/cljs-test-display/0.1.1/cljs-test-display-0.1.1.jar"
          "13099h797xp6wh0f4yly480q59xwkm63fba43y99ilzc647ipwn1")
         ("https://repo.maven.apache.org/maven2/com/cognitect/transit-clj/1.0.329/transit-clj-1.0.329.jar"
          "0sn9m8sfmm3p5dr9gz95j8fbkk7xip0iqs8ld6j0pkrzvff476l1")
         ("https://repo.maven.apache.org/maven2/com/cognitect/transit-cljs/0.8.269/transit-cljs-0.8.269.jar"
          "0nsiasm38lvq202v121bqn6y8gy8wh62s26s04xppzzxq09azrkc")
         ("https://repo.clojars.org/hiccup/hiccup/1.0.5/hiccup-1.0.5.jar"
          "1z07dh3qg9zzcwa8x31mnqxnkfsf2sbv315n43kxmnv1fkjagm0g")
         ,directory-watcher-jar
         ("https://repo.maven.apache.org/maven2/org/clojure/data.json/2.4.0/data.json-2.4.0.jar"
          "1pva908ndg2havnxyljipsbmqpwca6jjni9w64hd9v8y9scjygzc")
         ("https://repo.maven.apache.org/maven2/org/clojure/google-closure-library-third-party/0.0-20211011-0726fdeb/google-closure-library-third-party-0.0-20211011-0726fdeb.jar"
          "0nl840lynjdshb0hd803dqifg33ni1xrrx4yviylhbw1yjmnqlzw")
         ("https://repo.maven.apache.org/maven2/org/clojure/tools.cli/1.0.206/tools.cli-1.0.206.jar"
          "05pns6pzb9kkpknicabk2wdbiv4hi9wyr3w99aafmf8r35lx55vb")
         ("https://repo.clojars.org/ring/ring-core/1.9.5/ring-core-1.9.5.jar"
          "1fjwhcr54mfpc7yxsc4c4lqkgp3kq3v98sc6c07ki062f4n2xjld")
         ("https://repo.clojars.org/thheller/shadow-client/1.3.3/shadow-client-1.3.3.jar"
          "13avr26yxns3kcab46anf5z4lxmyn72qydvgppvv26vcf77acx0p")
         ("https://repo.clojars.org/thheller/shadow-cljsjs/0.0.22/shadow-cljsjs-0.0.22.jar"
          "1bljcig3hkn1nhfbg2w6apz8lwm8qk74qcwd8l2mbw1plfxa0fzn")
         ("https://repo.clojars.org/thheller/shadow-util/0.7.0/shadow-util-0.7.0.jar"
          "10fdbqrz7zcfan8x4aikl2i532dk9dz0dfxrww91mgynf0g90rp5")
         ("https://repo.clojars.org/clojure-future-spec/clojure-future-spec/1.9.0/clojure-future-spec-1.9.0.jar"
          "0n8b1hyhdvnsdhamkkd03lrkjskqyxgk3znf3x8k21w7v9s2mmsf")
         ("https://repo.clojars.org/meta-merge/meta-merge/1.0.0/meta-merge-1.0.0.jar"
          "1iq2xf10as0h1q4vqb51hq0xf211f6ijmrv28pjy01npwgiy5znp")
         ,jackson-core-jar
         ,msgpack-jar
         ("https://repo.maven.apache.org/maven2/org/clojure/core.memoize/1.0.253/core.memoize-1.0.253.jar"
          "1mhy3s8yjzyx47042za3b1d3nmp1bcqk83d2s30jdcra322hb4aa")
         ("https://repo.maven.apache.org/maven2/org/clojure/tools.analyzer/1.1.0/tools.analyzer-1.1.0.jar"
          "08fzw3srrppgq1d11sh1ghnyvi24ixa10kbqsncc7xyx7fybcs0k")
         ("https://repo.maven.apache.org/maven2/org/ow2/asm/asm/9.2/asm-9.2-sources.jar"
          "1dqgk1qw2i7936nllsdkwkbvpvynmy05xf0g9c3yiw1i0q0hgs41" compile)
         ("https://repo.maven.apache.org/maven2/com/cognitect/transit-js/0.8.874/transit-js-0.8.874.jar"
          "0289pwxxmdhb6gw8djrrdc6qa8jxcv4j105mkskmsmlmsv94nvmd")
         ,jna-jar
         ,slf4j-jar
         ("https://repo.maven.apache.org/maven2/commons-io/commons-io/2.10.0/commons-io-2.10.0-sources.jar"
          "0jajps3bhnxdd7dh6cr6bzhax4gvk6i2ssw30j8mz9vl4cj5djkz" compile)
         ("https://repo.clojars.org/crypto-equality/crypto-equality/1.0.0/crypto-equality-1.0.0.jar"
          "1y9q8v245n4v3h6sh92a1rlf9rvi7j1akvb0cf47cgg6q60rrlbx")
         ("https://repo.clojars.org/crypto-random/crypto-random/1.2.1/crypto-random-1.2.1.jar"
          "0b75799a2lilbrm9j6k5zx22iq7pfaw76rvjx72m6vdnsx38h4jw")
         ("https://repo.clojars.org/ring/ring-codec/1.1.3/ring-codec-1.1.3.jar"
          "0anzvwnjk6wj9d6k7x0qisfg3lkz6kbzrpcckvidmsh5m5dp666m")
         ,json-simple-jar
         ,javassist-jar
         ("https://repo.maven.apache.org/maven2/org/clojure/core.cache/1.0.225/core.cache-1.0.225.jar"
          "1cd5yrlm80fqpjs0461isx57s0ymmgxwi0iqm7cdnp6sgsaally1")
         ("https://repo.maven.apache.org/maven2/commons-codec/commons-codec/1.15/commons-codec-1.15-sources.jar"
          "1k29w0bh1z9chf2lxdibsnxsrjpi20yxpqj6p7nk7lwq485r86bh" compile)
         ("https://repo.maven.apache.org/maven2/org/clojure/data.priority-map/1.1.0/data.priority-map-1.1.0.jar"
          "0k3gxah05i1pgfqvqx2sc7v2yh3na3jiv1zkcvyin3zsf92aylgy"))))

(define shadow-babel-worker
  (package
    (name "shadow-cljs-babel-worker")
    (version "2.19.0")
    (source
     (origin
       (method url-fetch)
       (uri "https://codeload.github.com/thheller/shadow-cljs/tar.gz/8e7a7960e98c298e617ad7f6a62480a4564b1fc4")
       (file-name "shadow-cljs-2.19.0.tar.gz")
       (sha256 (base32 "1mhyrvy17bp4zhc5pggnlcgq9x9pxp78wfkrjranpsx1ayhd50sq"))))
    (build-system node-lock-build-system)
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (delete 'bootstrap)
          (add-before 'install-node-inputs 'select-worker
            (lambda _
              (chdir "packages/babel-worker")
              ;; Node can resolve the worker's dependencies in the Guix store.
              ;; Upstream uses ncc only to bundle them for distribution.
              (invoke "node" "-e"
                      "const fs=require('fs'), p=require('./package.json'), l=require('./package-lock.json'); delete p.dependencies['@vercel/ncc']; delete l.packages[''].dependencies['@vercel/ncc']; delete l.packages['node_modules/@vercel/ncc']; delete l.dependencies['@vercel/ncc']; for(const [f,x] of [['package.json',p],['package-lock.json',l]]) fs.writeFileSync(f, JSON.stringify(x))")))
          (replace 'build
            (lambda _
              (call-with-output-file "shadow-cljs.edn"
                (lambda (port)
                  (display "{:source-paths [] :builds {:babel-worker {:target :node-script :main shadow.cljs.npm.babel-worker/main :output-to \"babel-worker.js\" :js-options {:js-provider :require}}}}" port)))
              (invoke "java" "-Xmx2g" "-XX:ActiveProcessorCount=4" "-cp"
                      (string-join (list #$@shadow-bootstrap-classpath) ":")
                      "clojure.main" "-m" "shadow.cljs.devtools.cli"
                      "release" "babel-worker")))
          (replace 'check
            (lambda _ (invoke "node" "--check" "babel-worker.js")))
          (replace 'install
            (lambda _
              (let ((dir (string-append #$output "/shadow/cljs/dist")))
                (copy-recursively "node_modules" (string-append #$output "/node_modules"))
                (mkdir-p dir)
                (substitute* "babel-worker.js" (("^#!.*") ""))
                (call-with-output-file (string-append dir "/babel-worker.js")
                  (lambda (port)
                    (format port "module.paths.unshift('~a/node_modules');~%" #$output)
                    (display (call-with-input-file "babel-worker.js"
                               (@ (ice-9 textual-ports) get-string-all)) port)))
                (invoke "node" "--check" (string-append dir "/babel-worker.js"))))))))
    (native-inputs (cons (list "jdk" openjdk11) (node-inputs 'shadow-babel-worker)))
    (home-page "https://github.com/thheller/shadow-cljs")
    (synopsis "Babel transformation worker for shadow-cljs")
    (description "This worker translates JavaScript during ClojureScript compilation.")
    (license license:epl1.0)))

(define-public logseq-classpath-jars
  (cons shadow-babel-worker shadow-bootstrap-classpath))
