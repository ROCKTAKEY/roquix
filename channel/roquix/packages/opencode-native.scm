(define-module (roquix packages opencode-native)
  #:use-module (guix build-system cargo)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix base16)
  #:use-module (gnu packages base)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages assembly)
  #:use-module (gnu packages python)
  #:use-module (gnu packages web)
  #:use-module (roquix packages wasm)
  #:use-module ((roquix packages node-wasm) #:select (vscode-oniguruma))
  #:use-module ((roquix packages node-xyz) #:select (fff-native esbuild-0.28.2))
  #:use-module (guix git-download)
  #:use-module (gnu packages zig)
  #:use-module (gnu packages node)
  #:use-module (roquix packages zig-bootstrap)
  #:use-module (gnu packages perl)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module (roquix packages ghostty-vt))

(define-public (make-opencode-pty opencode-source)
  (package
    (name "opencode-pty")
    (version "0.6.0")
    (source opencode-source)
    (build-system cargo-build-system)
    (arguments
     (list
      #:install-source? #f
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'enter-daemon-source
            (lambda _
              (chdir "packages/process-daemon")
              (substitute* "src/service.rs"
                (("/bin/sh") (which "sh")))
              ;; The daemon clears the child environment. Test scripts need
              ;; the build tools even when spawned with an empty PATH.
              (call-with-output-file "/tmp/opencode-test-sh"
                (lambda (port)
                  (format port "#!~a~%export PATH=~s~%exec ~a \"$@\"~%"
                          (which "sh") (getenv "PATH") (which "sh"))))
              (chmod "/tmp/opencode-test-sh" #o755)
              (substitute* (append (list "src/daemon/server.rs" "src/daemon/sweep.rs")
                                   (find-files "tests" "\\.rs$"))
                (("/bin/sh") "/tmp/opencode-test-sh")
                (("/bin/cat") (which "cat"))
                (("/usr/bin/env") (which "env"))
                (("/usr/bin/true") (which "true")))))
          (add-after 'configure 'use-ghostty-library
            (lambda _
              ;; Cargo's links override supplies the library built from the
              ;; revision recorded alongside the daemon's Rust FFI bindings.
              (let ((port (open-file ".cargo/config" "a")))
                (format port "~%[target.~a.ghostty-vt]~%rustc-link-lib = ['static=ghostty-vt']~%rustc-link-search = ['native=~a/lib']~%"
                        #$(if (string=? (%current-system) "aarch64-linux")
                              "aarch64-unknown-linux-gnu" "x86_64-unknown-linux-gnu")
                        #$opencode-pty-ghostty-vt)
                (close-port port)))))))
    (native-inputs (list perl))
    (inputs (cargo-inputs 'opencode-pty #:module '(roquix packages rust-crates)))
    (home-page "https://github.com/anomalyco/opencode")
    (synopsis "Persistent terminal service for OpenCode")
    (description "OpenCode PTY owns terminal child processes and tracks their
terminal state using libghostty-vt.")
    (license license:expat)))

(define-public opentui-library
  (package
    (name "opentui-library")
    (version "0.8.4")
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeload.github.com/anomalyco/opentui/tar.gz/refs/tags/v" version))
              (file-name (string-append name "-" version ".tar.gz"))
              (sha256 (base32 "1bbqzcfdfxcf56kv800a5625cp6gz1iwglbl3xjfz0196dr2dahj"))))
    (build-system gnu-build-system)
    (supported-systems '("x86_64-linux"))
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (delete 'bootstrap)
               (replace 'configure
                 (lambda* (#:key inputs #:allow-other-keys)
                   (chdir "packages/native")
                   (setenv "HOME" (getcwd))
                   (invoke "sh" "scripts/prepare-zig-deps.sh")
                   (mkdir-p ".cache/ffmpeg/downloads")
                   (for-each
                    (lambda (name)
                      (symlink (assoc-ref inputs name)
                               (string-append ".cache/ffmpeg/downloads/" name)))
                    '("ffmpeg-9.0.2.tar.xz" "zlib-1.3.2.tar.gz"))
                   (mkdir-p ".cache/ffmpeg/sources")
                   (invoke "tar" "xf" (assoc-ref inputs "ffmpeg-9.0.2.tar.xz")
                           "-C" ".cache/ffmpeg/sources")
                   (substitute* ".cache/ffmpeg/sources/ffmpeg-9.0.2/configure"
                     (("/bin/sh") (which "sh")))
                   (for-each patch-shebang
                             (find-files ".cache/ffmpeg/sources" "configure$|\\.sh$"))
                   (substitute* "scripts/build-ffmpeg.ts"
                     (("if \\(result.status !== 0\\) throw") "if (result.status !== 0) console.error(result.stdout); if (result.status !== 0) throw")
                     (("#!/bin/sh") (string-append "#!" (which "sh")))
                     (("run\\(join\\(source, \"configure\"\\), configure, build\\)")
                      "run('sh', [join(source, 'configure'), ...configure], build)")
                     (("  await download\\(NASM_URL.*") "")
                     (("const nasm = .*") (string-append "const nasm = '" (which "nasm") "'\n"))
                     (("availableParallelism\\(\\)") (number->string (parallel-job-count))))
                   (invoke "node" "scripts/build-ffmpeg.ts" "--target=x86_64-linux")))
               (replace 'build
                 (lambda _
                   ;; The build graph also configures unused musl test targets.
                   (substitute* "build.zig"
                     (("if \\(require_video\\)") "if (require_video and std.mem.eql(u8, target_name, \"x86_64-linux\"))"))
                   (invoke "zig" "build" "-Doptimize=ReleaseFast" "-Drequire-video=true"
                           "-Dlibrary-target=x86_64-linux-gnu.2.17"
                           (string-append "-j" (number->string (parallel-job-count))))))
               (replace 'check
                 (lambda _ (invoke "readelf" "-h" "lib/x86_64-linux/libopentui.so")))
               (replace 'install
                 (lambda _
                   (invoke "patchelf" "--set-rpath" #$(file-append glibc "/lib")
                           "lib/x86_64-linux/libopentui.so")
                   (install-file "lib/x86_64-linux/libopentui.so"
                                         (string-append #$output "/lib")))))))
    (native-inputs
     (append `(("zig" ,zig-0.17) ("node" ,node-latest) ("nasm" ,nasm) ("patchelf" ,patchelf) ("perl" ,perl))
             (map (lambda (entry)
                    (let ((url (car entry)) (digest (cadr entry)))
                      (list (basename url)
                            (origin (method url-fetch) (uri url)
                                    (sha256 (base16-string->bytevector digest))))))
                  '(("https://ffmpeg.org/releases/ffmpeg-9.0.2.tar.xz"
                     "8c3850283eb25fa026482078a04051e0be17347b09ef81a0849bec15a96e002e")
                    ("https://zlib.net/fossils/zlib-1.3.2.tar.gz"
                     "bb329a0a2cd0274d05519d61c667c062e06990d72e125ee2dfa8de64f0119d16")))))
    (home-page "https://github.com/anomalyco/opentui")
    (synopsis "Native renderer for OpenTUI")
    (description "OpenTUI provides the native terminal renderer used by OpenCode.")
    (license (list license:expat license:lgpl2.1+))))

(define-public opencode-fff
  (package
    (inherit fff-native)
    (version "0.10.5")
    (source
     (origin
       (method url-fetch)
       (uri "https://codeload.github.com/dmtrKovalenko/fff/tar.gz/459ebcdbdba094843fe5339a1a7f7dae4ced2d82")
       (file-name (string-append "fff-" version ".tar.gz"))
       (sha256 (base32 "02v2z1dyn198r99f9mak1yzs046rpa2hmqkq5ixk62q9pix9jpb0"))))
    (inputs (cargo-inputs 'opencode-fff #:module '(roquix packages rust-crates)))))

(define-public bun-pty-library
  (package
    (name "bun-pty-library")
    (version "0.4.11")
    (source
     (origin
       (method url-fetch)
       (uri "https://codeload.github.com/sursaone/bun-pty/tar.gz/a582ae17cc6c41cb890b142c48669936541339c7")
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256 (base32 "0y0kjsnyq9hdb5rs4pk2imb8ccfkviwkd72hq643jfzqf52665qx"))))
    (build-system cargo-build-system)
    (arguments
     (list #:install-source? #f
           #:phases
           #~(modify-phases %standard-phases
               (add-after 'unpack 'enter-crate (lambda _ (chdir "rust-pty")))
               (replace 'install
                 (lambda _ (install-file "target/release/librust_pty.so"
                                         (string-append #$output "/lib")))))))
    (inputs (cargo-inputs 'opencode-bun-pty #:module '(roquix packages rust-crates)))
    (home-page "https://github.com/sursaone/bun-pty")
    (synopsis "Pseudoterminal library for Bun")
    (description "This library exposes native pseudoterminals to Bun through FFI.")
    (license license:expat)))

(define (github-archive repository tag hash)
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/" repository "/tar.gz/" tag))
    (file-name (string-append (basename repository) "-" tag ".tar.gz"))
    (sha256 (base32 hash))))

(define-public opencode-tree-sitter-wasm
  (package
    (name "opencode-tree-sitter-wasm")
    (version "0.25.10")
    (source (github-archive "tree-sitter/tree-sitter" (string-append "v" version)
                            "0k7l7zfdr9s4ipl1x7drqb6wf9xrfaji04kfxwb2n09pfm9l0l5d"))
    (build-system gnu-build-system)
    (arguments
     (list #:strip-binaries? #f
           #:phases
           #~(modify-phases %standard-phases
               (delete 'bootstrap)
               (replace 'configure
                 (lambda* (#:key inputs #:allow-other-keys)
                   (setenv "EM_CACHE" (string-append (getcwd) "/em-cache"))
                   (for-each (lambda (name)
                               (let ((dir (string-append "grammars/" name)))
                                 (mkdir-p dir)
                                 (invoke "tar" "xf" (assoc-ref inputs name)
                                         "--strip-components=1" "-C" dir)))
                             '("javascript" "typescript" "markdown" "zig"))))
               (replace 'build
                 (lambda _
                   (invoke "python3" #$(local-file (search-path %load-path
                                                     "roquix/packages/opencode/build-parsers.py"))
                           (string-append (getcwd) "/dist"))))
               (replace 'check
                 (lambda _
                   (for-each (lambda (file) (invoke "wasm-validate" file))
                             (find-files "dist" "\\.wasm$"))))
               (replace 'install
                 (lambda _ (copy-recursively "dist" #$output))))))
    (native-inputs
     (list (list "emcc" emscripten-4) (list "python" python)
           (list "esbuild" esbuild-0.28.2) (list "wabt" wabt)
           (list "javascript" (github-archive "tree-sitter/tree-sitter-javascript" "v0.25.0"
                                              "11lb89l490i3szypdbbsga30apa48chkkdi0dncivh1x7llgq4lp"))
           (list "typescript" (github-archive "tree-sitter/tree-sitter-typescript" "v0.23.2"
                                              "10w97qpysywkbpzlvcxmf0l6g78mk291i6gqnaiih4ldmq8yfk1c"))
           (list "markdown" (github-archive "tree-sitter-grammars/tree-sitter-markdown" "v0.5.1"
                                            "05p22mdps992s01jkvn67zlr5dq0nq4v7mia10d0z2dlaidgxbxc"))
           (list "zig" (github-archive "tree-sitter-grammars/tree-sitter-zig" "v1.1.2"
                                       "09fgshm140dqp40yjgdq2n5jqz4g1pbqdmz5j5vfr45akw2nfbb1"))))
    (home-page "https://tree-sitter.github.io/tree-sitter/")
    (synopsis "Tree-sitter runtime and grammars for OpenTUI")
    (description "These WebAssembly modules parse JavaScript, TypeScript, TSX,
Markdown, and Zig in OpenCode's terminal interface.")
    (license license:expat)))

(define-public opencode-ghostty-web-wasm
  (package
    (name "opencode-ghostty-web-wasm")
    (version "0.3.0-e91e38a")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference (url "https://github.com/anomalyco/ghostty-web")
                           (commit "e91e38a9ceb13c566ddfa15185a9393849f712a9")))
       (file-name (git-file-name "ghostty-web" "e91e38a9ceb13c566ddfa15185a9393849f712a9"))
       (sha256 (base32 "1msm2qiis5k0mws2qjk88w6hpig3g6k6fvysqq0b9h4amksiwzgq"))))
    (build-system gnu-build-system)
    (arguments
     (list #:strip-binaries? #f
           #:phases
           #~(modify-phases %standard-phases
               (delete 'bootstrap)
               (replace 'configure
                 (lambda* (#:key inputs #:allow-other-keys)
                   (chdir "ghostty")
                   (invoke "tar" "xf" (assoc-ref inputs "ghostty") "--strip-components=1")
                   (invoke "patch" "-p1" "-i" "../patches/ghostty-wasm-api.patch")
                   (mkdir "deps")
                   (for-each (lambda (input)
                               (when (string-prefix? "zig-dep:" (car input))
                                 (let ((dir (string-append "deps/" (substring (car input) 8))))
                                   (mkdir dir)
                                   (invoke "tar" "xf" (cdr input) "--strip-components=1" "-C" dir))))
                             inputs)))
               (replace 'build
                 (lambda _
                   (setenv "HOME" (getcwd))
                   (invoke "zig" "build" "--system" (string-append (getcwd) "/deps")
                           "-Demit-lib-vt=true" "-Dtarget=wasm32-freestanding"
                           "-Doptimize=ReleaseSmall" "-Dversion-string=1.3.2-dev")))
               (replace 'check (lambda _ (invoke "wasm-validate" "zig-out/bin/ghostty-vt.wasm")))
               (replace 'install
                 (lambda _ (install-file "zig-out/bin/ghostty-vt.wasm" #$output))))))
    (native-inputs
     (append
      (list (list "zig" zig-0.15) (list "wabt" wabt)
            (list "ghostty" (github-archive "ghostty-org/ghostty"
                                            "f9194f93deeec82670771fc3909132b37356b155"
                                            "14cc107mkszch12pmfk8kf9hip9pfplyz8ndasx13xm25v9556x2")))
      (map (lambda (entry)
             (list (string-append "zig-dep:" (car entry))
                   (origin (method url-fetch) (uri (cadr entry))
                           (sha256 (base32 (caddr entry))))))
           '(
             ("N-V-__8AABzkUgISeKGgXAzgtutgJsZc0-kkeqBBscJgMkvy"
              "https://deps.files.ghostty.org/glslang-12201278a1a05c0ce0b6eb6026c65cd3e9247aa041b1c260324bf29cee559dd23ba1.tar.gz"
              "1dcpm70fhxk07vk37f5l0hb9gxfv6pjgbqskk8dfbcwwa2xyv8hl")
             ("N-V-__8AADfzAwBDgpEcrVAlvd2ymLb-fFo7h-vfQKWaJxE4"
              "https://deps.files.ghostty.org/ghostty-themes-release-20260615-163819-6e33c6b.tgz"
              "0jbd87a97483dcc2b8gjchbldw4sa8f0mqdpvfbj7jvypa5d60m2")
             ("N-V-__8AANb6pwD7O1WG6L5nvD_rNMvnSc9Cpg1ijSlTYywv"
              "https://deps.files.ghostty.org/spirv_cross-1220fb3b5586e8be67bc3feb34cbe749cf42a60d628d2953632c2f8141302748c8da.tar.gz"
              "1qspcsx56v0mddarb6f05i748wsl2ln3d8863ydsczsyqk7nyaxm")
             ("uucode-0.2.0-ZZjBPqZVVABQepOqZHR7vV_NcaN-wats0IB6o-Exj6m9"
              "https://deps.files.ghostty.org/uucode-0.2.0-ZZjBPqZVVABQepOqZHR7vV_NcaN-wats0IB6o-Exj6m9.tar.gz"
              "15az8qzp0rg5qj8ma0dam9j8jbf4wwb7wxsiq3iymmlb9w7yxayh")
             ("z2d-0.10.0-j5P_Hu-6FgBsZNgwphIqh17jDnj8_yPtD8yzjO6PpHRQ"
              "https://deps.files.ghostty.org/z2d-0.10.0-j5P_Hu-6FgBsZNgwphIqh17jDnj8_yPtD8yzjO6PpHRQ.tar.gz"
              "1xwpcw2awxf2r1kz27m0j4pzpi5g92gd1i2mzqvhkvnmxyi1vwk9")
             ("zig_js-0.0.0-rjCAV-6GAADxFug7rDmPH-uM_XcnJ5NmuAMJCAscMjhi"
              "https://deps.files.ghostty.org/zig_js-04db83c617da1956ac5adc1cb9ba1e434c1cb6fd.tar.gz"
              "18vkzib7xgvk4g1xk18070w3yfg9kjnqc0q9p029blqmc3jih82c")))))
    (home-page "https://github.com/anomalyco/ghostty-web")
    (synopsis "Ghostty terminal emulator for the OpenCode web interface")
    (description "This module provides the WebAssembly ABI of the locked ghostty-web revision.")
    (license license:expat)))

(define-public opencode-oniguruma-wasm
  (package
    (inherit vscode-oniguruma)
    (name "opencode-oniguruma-wasm")
    (version "1.7.0")
    (source (github-archive "microsoft/vscode-oniguruma" "v1.7.0"
                            "1451rsqrk3cqqa2r229aq9wjgkhbhw4lrh1m8h102cqdcyfjliqf"))
    ;; Shiki calls the named C exports directly and supplies its own JS loader.
    (arguments
     (substitute-keyword-arguments (package-arguments vscode-oniguruma)
       ((#:phases phases)
        #~(modify-phases #$phases
            (replace 'build
              (lambda _
                (invoke "cmake" "--build" "onig-build" "--target" "onig"
                        "-j" (number->string (parallel-job-count)))
                (invoke "em++" "-O2" "--minify" "0" "--no-entry"
                        "src/onig.cc" "-Ideps/oniguruma/src" "-Ionig-build"
                        (car (find-files "onig-build" "^libonig\\.a$"))
                        "-sFILESYSTEM=0" "-sALLOW_MEMORY_GROWTH=1"
                        "-o" "onig.js")))
            (replace 'check
              (lambda _
                (invoke "node" "-e"
                        "const m=new WebAssembly.Module(require('node:fs').readFileSync('onig.wasm')); if (!WebAssembly.Module.exports(m).some(x=>x.name==='createOnigScanner')) process.exit(1)")))
            (replace 'install (lambda _ (install-file "onig.wasm" #$output)))))))))
