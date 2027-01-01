(define-module (roquix packages libskk)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module ((gnu packages language) #:select (libskk))
  #:use-module ((gnu packages fcitx5) #:select (fcitx5-skk))
  #:use-module ((gnu packages) #:select (%patch-path search-patches)))

(define libskk-upstream libskk)
(define fcitx5-skk-upstream fcitx5-skk)

(define-public libskk-sticky-shift
  (package
    (inherit libskk-upstream)
    (name "libskk-sticky-shift")
    (source
     (origin
       (inherit (package-source libskk-upstream))
       (patches
        (parameterize
            ((%patch-path
              (map (lambda (directory)
                     (string-append directory "/roquix/packages/patches"))
                   %load-path)))
          (search-patches
           "libskk-sticky-shift-during-conversion.patch"
           "libskk-sticky-shift-empty-okuri.patch"
           "libskk-sticky-shift-dict-edit.patch")))))
    (synopsis "Japanese kana-to-kanji conversion library with input fixes")
    (description
     "This variant of libskk lets a sticky shift key such as Henkan bound
to @code{start-preedit-no-delete} commit the current candidate and start
a new preedit.  Backspace cancels an empty okuri boundary without deleting
the preceding kana.  With egg-like newline enabled, Return confirms an
inner candidate without registering the unfinished dictionary entry.")))

(define-public fcitx5-skk-sticky-shift
  (package
    (inherit fcitx5-skk-upstream)
    (name "fcitx5-skk-sticky-shift")
    (inputs (modify-inputs (package-inputs fcitx5-skk-upstream)
              (replace "libskk" libskk-sticky-shift)))
    (synopsis "Input method engine for Fcitx5, which uses libskk as its backend")
    (description
     "This is fcitx5-skk built against @code{libskk-sticky-shift}.
Use it instead of @code{fcitx5-skk} with a typing rule that maps a
non-printable key such as Henkan or Hiragana_Katakana to sticky
shift, so that pressing that key while a conversion candidate is
displayed starts the next conversion.  @code{EggLikeNewLine} also applies
during dictionary registration.  The two packages install the
same Fcitx5 plugin files, so do not install both at the same time.")))
