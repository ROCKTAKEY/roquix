(define-module (roquix packages logseq db-classpath)
  #:use-module (guix download)
  #:use-module (guix packages))

;; Additional Clojure and ClojureScript sources for the database edition.
;; Keep the compiler and its bootstrap dependencies shared with OG.
(define-public db-git-sources
  (list
   (list "clj-fractional-indexing"
         (origin
           (method url-fetch)
           (uri "https://codeload.github.com/logseq/clj-fractional-indexing/tar.gz/1087f0fb18aa8e25ee3bbbb0db983b7a29bce270")
           (file-name "clj-fractional-indexing-1087f0fb.tar.gz")
           (sha256 (base32 "1s8fjjx4bz4jzdcw7vqsivfblg7xk0g7pn72bwv1zphczq3vsr5c"))))
   (list "hsx"
         (origin
           (method url-fetch)
           (uri "https://codeload.github.com/logseq/hsx/tar.gz/21615ffa2aa530cc830e3464b793a53ef4fdd18c")
           (file-name "hsx-21615ffa.tar.gz")
           (sha256 (base32 "1jkslw06z62wyi3rz7vjdv3ivkfwspgayhfnykhsgs9kms0pifyf"))))
   (list "glogi"
         (origin
           (method url-fetch)
           (uri "https://codeload.github.com/lambdaisland/glogi/tar.gz/30328a045141717aadbbb693465aed55f0904976")
           (file-name "glogi-30328a04.tar.gz")
           (sha256 (base32 "08j91137n06z05pv45625zvnk9dm0sp7xfbpnrhvkah30qwciizw"))))
   (list "malli"
         (origin
           (method url-fetch)
           (uri "https://codeload.github.com/metosin/malli/tar.gz/52ea58a36ff5172b38dfc526ca638afa7226a4a0")
           (file-name "malli-52ea58a3.tar.gz")
           (sha256 (base32 "0h6dd119d1dlfdv2769c7zir5gddcap5x4a88ivq4hjrgf9jcaqx"))))
   (list "cljs-time"
         (origin
           (method url-fetch)
           (uri "https://codeload.github.com/logseq/cljs-time/tar.gz/5704fbf48d3478eedcf24d458c8964b3c2fd59a9")
           (file-name "cljs-time-5704fbf4.tar.gz")
           (sha256 (base32 "0jmspn7b0vprfdzxw082dlbx00akh965r2alq643ff43glbhi4cx"))))
   (list "logseq-schema"
         (origin
           (method url-fetch)
           (uri "https://codeload.github.com/logseq/logseq-schema/tar.gz/6eeb51cd6d80bbffa0873c1e79790dc1f4ff68cf")
           (file-name "logseq-schema-6eeb51cd.tar.gz")
           (sha256 (base32 "0mh7l1h6jhkrk7snw2is5hhrv4h4gvcy0s6dkkzgadwwddpf7ham"))))
   (list "datascript"
         (origin
           (method url-fetch)
           (uri "https://codeload.github.com/logseq/datascript/tar.gz/b08f3a38a7fa519571f488821ac14e1fd4f71b40")
           (file-name "datascript-b08f3a38.tar.gz")
           (sha256 (base32 "02pcly4pv7xja2iaw66qqbl14j6x1m2k34a97drwvn080yj5687k"))))
   (list "rfx"
         (origin
           (method url-fetch)
           (uri "https://codeload.github.com/logseq/rfx/tar.gz/d37aaceb37fcaf969c5cd04646dfdb985d65d3c2")
           (file-name "rfx-d37aaceb.tar.gz")
           (sha256 (base32 "1gdzlf3jxq6l423gs4n8mkb6fyqjc1wnkl5p6i2plynh9vvk6inr"))))
   (list "cljc-fsrs"
         (origin
           (method url-fetch)
           (uri "https://codeload.github.com/open-spaced-repetition/cljc-fsrs/tar.gz/eeef3520df664e51c3d0ba2031ec2ba071635442")
           (file-name "cljc-fsrs-eeef3520.tar.gz")
           (sha256 (base32 "1ha3jkmjs7k1648malhwqmvlpr1ph4czszqck2hy80f9kcbmwbvk"))))))

(define-public db-source-paths
  '("src/dev-cljs"
    "src/test"
    "src/main"
    "src/electron"
    "src/resources"
    ".deps/cljs-time/src"
    ".deps/glogi/src"
    ".deps/glogi/resources"
    ".deps/datascript/src"
    ".deps/hsx/src"
    ".deps/rfx/modules/rfx/src"
    ".deps/rfx/modules/re-frame-bridge/src"
    ".deps/cljc-fsrs/src"
    ".deps/cljc-fsrs/resources"
    "deps/common/src"
    "deps/common/resources"
    "deps/db-sync/src"
    "deps/db-sync/test"
    "resources"
    "deps/graph-parser/src"
    ".deps/logseq-schema/src"
    "deps/outliner/src"
    "deps/publishing/src"
    "deps/shui/src"
    ".deps/malli/src"
    ".deps/malli/resources"
    "deps/db/src"
    ".deps/clj-fractional-indexing/src"
    ".deps/clj-fractional-indexing/resources"))

(define-public db-source-jars
  (list
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/metosin/reitit-core/0.10.1/reitit-core-0.10.1.jar")
     (sha256 (base32 "1ddfm9vz6xbr0dd6z5lxvhxvbsim29mikzzgairrkn8y9i16207f")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/org/clojars/tiensonqin/persistent-sorted-set/0.1.2/persistent-sorted-set-0.1.2.jar")
     (sha256 (base32 "1cjhy8f0nzznmxf9vsn2m3bym3xfdyj5qv48pz57a9jb9yv6cdww")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/borkdude/rewrite-edn/0.5.9/rewrite-edn-0.5.9.jar")
     (sha256 (base32 "1g08jcfql3m5rjv0wypabiq6q851rmvxxh5g1vz9cwmp9dd537v2")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/camel-snake-kebab/camel-snake-kebab/0.4.3/camel-snake-kebab-0.4.3.jar")
     (sha256 (base32 "1j627a99ccc4v0v83c8670vdnsp69cjk7ba0ga2xf433fwsz74c1")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/cljs-bean/cljs-bean/1.9.0/cljs-bean-1.9.0.jar")
     (sha256 (base32 "129bvlbq3x92p4y1pyikzg774wxf28kxz1qvqqd7mj7bqilwc2gq")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/cljs-http/cljs-http/0.1.49/cljs-http-0.1.49.jar")
     (sha256 (base32 "05shwyf89897zxyjd8y71khkynrwqcj15aqnkz45x1ib1gff9w8r")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/com/cognitect/transit-cljs/0.8.280/transit-cljs-0.8.280.jar")
     (sha256 (base32 "06hwd00wh0qh5dynf69jnk20az97xmnz5flpk7118qj11v1x8yhm")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/expound/expound/0.9.0/expound-0.9.0.jar")
     (sha256 (base32 "0p7r33hglnl93v0sxbvspbl9khcbs69xd2vaz8dkbq0qk5h758yn")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/fipp/fipp/0.6.29/fipp-0.6.29.jar")
     (sha256 (base32 "1wh5xwdrw39fgdif9vm9lrzx8s1di0c3iswim48ww4y06nh8jryv")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/funcool/promesa/11.0.678/promesa-11.0.678.jar")
     (sha256 (base32 "1wif8nwdbpchwg56fz47ymjnflmva0fzy0bw1s6bacnac472pmza")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/instaparse/instaparse/1.5.0/instaparse-1.5.0.jar")
     (sha256 (base32 "09ycarggx3sjxk8yjsgp55gh6svgagip3b76fd4i26jdlzrxdg62")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/metosin/reitit-frontend/0.10.1/reitit-frontend-0.10.1.jar")
     (sha256 (base32 "0njd9v7wriahiiqz59b7lnybi4h001z8rr9kl4bv1khjl3n55cs8")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/org/babashka/cli/0.8.67/cli-0.8.67.jar")
     (sha256 (base32 "163mx4aq7fff5r2klrfzlxid864b6r9brcjv09k5n1wfcnzrpnqs")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/org/clj-commons/hickory/0.7.7/hickory-0.7.7.jar")
     (sha256 (base32 "07iqxf71i81z2vmb80kxd1zvch48vh45nnnfbdqq056b652xj0ay")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/org/clj-commons/humanize/1.2/humanize-1.2.jar")
     (sha256 (base32 "19r75sdnmw6yl6nk3xrdrhilppp33kyhzaqhfda3rl1hmkablkyb")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/org/clojure/core.async/1.8.741/core.async-1.8.741.jar")
     (sha256 (base32 "0nk5kjfcg5rfvc0kmg6iw80yyn99nd1aijqk34zg9075y2j8k118")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/org/clojure/core.match/1.1.0/core.match-1.1.0.jar")
     (sha256 (base32 "0lwgk7xz7wlp2a9bmxqk1pncv8sz0j13711rf6ysfn8866v7lifp")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/tick/tick/1.0/tick-1.0.jar")
     (sha256 (base32 "0liyvlwck30smpwjzg9zzzsxhrgfp9mhsw254b3fqsc6jl6wnpab")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/rewrite-clj/rewrite-clj/1.1.49/rewrite-clj-1.1.49.jar")
     (sha256 (base32 "11vgc4m0dw2w0hnsn7avfjkjbgxfllja87rl97wgskzw6gjzfkdv")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/noencore/noencore/0.3.8/noencore-0.3.8.jar")
     (sha256 (base32 "1p97dyy8fccasjx7bm0xcnxn91aqj29n7qjx175pyqp9ry94akpb")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/io/github/tonsky/extend-clj/0.1.0/extend-clj-0.1.0.jar")
     (sha256 (base32 "1lmq3rf0x9vv71nqx2dfykjfxi02vjs0mjsv5xv1l3fi2iz0czjs")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/borkdude/edamame/1.5.37/edamame-1.5.37.jar")
     (sha256 (base32 "1a65jw5jhbsmng97ghnrh57crmzpp86bv7c3f15bkl2ja86hdrjf")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/mvxcvi/arrangement/2.1.0/arrangement-2.1.0.jar")
     (sha256 (base32 "1j1rkwrs4wm8zk9v7ilgpnyav5sipdd2bmb83sazh392blw52wpk")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/org/clojure/test.check/1.1.3/test.check-1.1.3.jar")
     (sha256 (base32 "0jdnf9gmbm6fcmphrv0s5dskv7lx1agi4k9zzd14fww276qkf1lb")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/com/widdindustries/cljc.java-time/0.1.21/cljc.java-time-0.1.21.jar")
     (sha256 (base32 "0hxckvp1444lxyjvv7swfr6xwhp8hbvfq9nh8ap1fhapwnq4jywm")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/org/clojure/tools.analyzer.jvm/1.3.2/tools.analyzer.jvm-1.3.2.jar")
     (sha256 (base32 "0gb941k4m0fffqm9dgpr0z1q489hzjgl7mgk0prq24m20n9db8nq")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/com/cognitect/transit-clj/1.0.333/transit-clj-1.0.333.jar")
     (sha256 (base32 "1yxycg522gp9zvh3kkhz6nvrdsmm3q69a2vpabmxv5fg0ah540wf")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/org/clojure/data.json/2.5.2/data.json-2.5.2.jar")
     (sha256 (base32 "1cyyvlgj1pgl58zir7gpvs4sih12m33dfp3yx8qv6chxjqqcff09")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/org/clojure/tools.cli/1.1.230/tools.cli-1.1.230.jar")
     (sha256 (base32 "1k82l4yd9kc7fllz31k6vaslqavyhmi6q0fxnilg8gx476sk0rli")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/org/clojure/tools.reader/1.6.0/tools.reader-1.6.0.jar")
     (sha256 (base32 "1gincj2m2rbzrki4qrlw59bkdv6qm4d7jd597pglh9dnydaw2v83")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/com/widdindustries/time-literals/0.1.10/time-literals-0.1.10.jar")
     (sha256 (base32 "1r29y3z7q4jrbnpf6ms4x475p9dyjigk8ajkjl7zkbxm3p70bg2i")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/org/flatland/ordered/1.15.12/ordered-1.15.12.jar")
     (sha256 (base32 "1q15k4pkx1pbaniy2rzybbwl737qlm2i1dqq97wjh2fx74vzs01p")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/org/clojure/core.memoize/1.1.266/core.memoize-1.1.266.jar")
     (sha256 (base32 "13pi4sngihgg3i11m7gbhk2gc8da0xbgc42aipkgb8chdlfs54jp")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/org/clojure/tools.analyzer/1.2.0/tools.analyzer-1.2.0.jar")
     (sha256 (base32 "1frk02yijy9van4g1dvqxrqsmhs78icki9ih1ib7zmsgxyksa0bq")))
   (origin
     (method url-fetch)
     (uri "https://repo.clojars.org/com/widdindustries/cljs.java-time/0.1.20/cljs.java-time-0.1.20.jar")
     (sha256 (base32 "14wbs72l7ns8nzp8fqqin8vyigdn76ypahxy3cw72jy054f72n7s")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/org/clojure/core.rrb-vector/0.2.1/core.rrb-vector-0.2.1.jar")
     (sha256 (base32 "02lr862f1yzjszj3439gf0qhfm7kzighy65xi13fraqr2j8c2kgh")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/org/clojure/core.cache/1.1.234/core.cache-1.1.234.jar")
     (sha256 (base32 "0qrgjzgki4j602l5np3jy6q1infwlw0giidji2900yyv9q27345s")))
   (origin
     (method url-fetch)
     (uri "https://repo.maven.apache.org/maven2/org/clojure/data.priority-map/1.2.0/data.priority-map-1.2.0.jar")
     (sha256 (base32 "1w02x9yz2sjkwii093vkb15y7hvzi4bdzrpgs7hgri6cl4k3clm4")))))
