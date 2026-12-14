(define-module (roquix packages tablepro)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix build-system cargo)
  #:use-module (guix build-system meson)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages commencement)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages gettext)
  #:use-module (gnu packages ghostscript)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages gnome)
  #:use-module (gnu packages gtk)
  #:use-module (gnu packages guile)
  #:use-module (gnu packages kerberos)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages llvm)
  #:use-module (gnu packages perl)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages rust)
  #:use-module (gnu packages sqlite)
  #:use-module (gnu packages ssh)
  #:use-module (gnu packages xml))

;; TablePro targets GNOME 50.
(define glib-for-tablepro
  (package
    (inherit glib)
    (version "2.88.2")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "mirror://gnome/sources/glib/2.88/glib-"
                           version ".tar.xz"))
       (sha256
        (base32 "0kz7i2nzkh27l7flpjwk1ahjbp8zixmmh5s3y5bl52hccid22gyg"))))
    (outputs '("out"))
    (arguments
     (list #:configure-flags
           #~(list "-Dtests=false" "-Dselinux=disabled"
                   "-Dman-pages=disabled" "-Dintrospection=disabled")
           #:tests? #f))))

(define libadwaita-for-tablepro
  (package
    (inherit libadwaita)
    (version "1.9.1")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "mirror://gnome/sources/libadwaita/1.9/libadwaita-"
                           version ".tar.xz"))
       (sha256
        (base32 "0rhsqivm76k1nw81h7vlib42wj2hc2iyyz3h4l4jfvd57sxlvqra"))))))

(define remove-prebuilt
  (with-extensions (list guile-json-4)
    #~(lambda _
        (use-modules (json) (ice-9 regex) (rnrs bytevectors))

        (define mz-file? (file-header-match (string->utf8 "MZ")))
        (define wasm-file? (file-header-match (string->utf8 "\x00asm")))
        (define java-class-file?
          (file-header-match
           (uint-list->bytevector '(#xcafebabe) 'big 4)))

        (define (prebuilt? file info)
          (and (eq? 'regular (stat:type info))
               (or (string-match
                    "\\.(a|aar|class|dll|dylib|exe|jar|lib|o|obj|pyc|rlib|so|wasm|zip)$"
                    (string-downcase file))
                   ;; gettext-sys bundles compiled Java and C# probes.
                   (string-match "/gettext-sys-[^/]+/gettext-[^/]+\\.tar\\.xz$"
                                 file)
                   (elf-file? file)
                   (ar-file? file)
                   (mz-file? file)
                   (wasm-file? file)
                   (java-class-file? file))))

        (define crates (make-hash-table))
        (define files (find-files "." prebuilt? #:fail-on-error? #t))
        (for-each
         (lambda (file)
           (delete-file file)
           (when (string-prefix? "./vendor/" file)
             (let ((crate (string-take file (string-index file #\/
                                                          (string-length "./vendor/")))))
               (hash-set! crates crate
                          (cons (string-drop file (+ 1 (string-length crate)))
                                (hash-ref crates crate '()))))))
         files)

        ;; Preserve the package checksum and hashes of all remaining files.
        (hash-for-each
         (lambda (crate removed)
           (let* ((manifest (string-append crate "/.cargo-checksum.json"))
                  (data (call-with-input-file manifest json->scm))
                  (hashes (assoc-ref data "files")))
             (for-each (lambda (name)
                         (unless (assoc name hashes)
                           (error "Missing Cargo checksum" crate name))
                         (set! hashes (assoc-remove! hashes name)))
                       removed)
             (call-with-output-file manifest
               (lambda (port)
                 (scm->json (assoc-set! data "files" hashes) port)))))
         crates)
        (format #t "Removed ~a prebuilt files and archives~%" (length files)))))

(define-public tablepro
  (package
    (name "tablepro")
    (version "0.1.0-beta.5")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://github.com/TableProApp/TablePro/releases/"
                           "download/linux-v" version "/tablepro-" version
                           ".tar.xz"))
       (sha256
        (base32 "0shpmmw8k5ifapa27khhrm3qb0yjmk7pisvnd7nwqspiwlp0y1ip"))))
    (build-system meson-build-system)
    (arguments
     (list
      #:configure-flags #~(list "-Dposthog_key=")
      #:imported-modules (append %meson-build-system-modules
                                 %cargo-build-system-modules)
      #:modules '((guix build meson-build-system)
                  ((guix build cargo-build-system) #:prefix cargo:)
                  (guix build utils))
      #:phases
      #~(modify-phases %standard-phases
          ;; Patching shebangs in vendored crates would invalidate their hashes.
          (add-after 'patch-source-shebangs 'unpack-vendor
            (lambda* (#:key inputs #:allow-other-keys)
              (invoke "tar" "xf" (assoc-ref inputs "tablepro-vendor.tar.xz"))))
          (add-after 'unpack-vendor 'remove-prebuilt #$remove-prebuilt)
          (add-before 'configure 'configure-cargo
            (lambda args
              ;; Cargo's configure phase removes Cargo.lock.  Keep the
              ;; release lockfile and the per-file checksums from upstream.
              (rename-file "Cargo.lock" "Cargo.lock.saved")
              (apply (assoc-ref cargo:%standard-phases 'configure)
                     #:vendor-dir "vendor" args)
              (rename-file "Cargo.lock.saved" "Cargo.lock")
              ;; Cargo also needs the source replacement for the pinned
              ;; rust-postgres fork, which is absent from the crates.io index.
              (delete-file ".cargo/config")
              (copy-file "vendor/cargo-config.toml" ".cargo/config.toml")
              (setenv "CARGO_NET_OFFLINE" "true")
              (setenv "CARGO_BUILD_JOBS" (number->string (parallel-job-count)))
              (setenv "CARGO_PROFILE_RELEASE_LTO" "thin")
              (chdir "linux")))
          ;; The full workspace suite requires a graphical session and D-Bus.
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (invoke "./crates/app/tablepro" "--version"))))
          (add-after 'install 'wrap-tablepro
            (lambda _
              (wrap-program (string-append #$output "/bin/tablepro")
                `("PATH" prefix (,(string-append #$openssh "/bin")))
                `("XDG_DATA_DIRS" prefix
                  (,(string-append #$output "/share")
                   ,(string-append #$gtksourceview "/share")))))))))
    (native-inputs
     (list
      (origin
        (method url-fetch)
        (uri (string-append "https://github.com/TableProApp/TablePro/releases/"
                            "download/linux-v" version "/tablepro-" version
                            "-vendor.tar.xz"))
        (file-name "tablepro-vendor.tar.xz")
        (sha256
         (base32 "0zhcgwd6i6vxziv10ygcf43yj3lhpbsgbqf0447lwlrd6x2pfn8v")))
      rust (list rust "cargo") clang cmake-minimal desktop-file-utils
      gcc-toolchain gettext-minimal (list gtk "bin") libxml2 perl pkg-config))
    (inputs
     (list bash-minimal glib-for-tablepro gtk libadwaita-for-tablepro
           gtksourceview lcms libseccomp mit-krb5 openssh sqlite-next))
    (home-page "https://tablepro.app")
    (synopsis "Graphical database client for SQL and NoSQL databases")
    (description
     "TablePro provides a GTK interface for browsing database schemas,
running queries and editing records.  It supports SSH tunnels and multiple
database engines including PostgreSQL, MySQL, SQLite and Redis.")
    (license license:agpl3+)))
