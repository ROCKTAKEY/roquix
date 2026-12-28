(define-module (roquix build-system flutter)
  #:use-module ((roquix build-system dart) #:prefix dart:)
  #:use-module (guix build-system)
  #:use-module (guix utils)
  #:use-module (gnu packages admin)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages base)
  #:use-module (gnu packages build-tools)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages commencement)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages fontutils)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages gl)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages gnome)
  #:use-module (gnu packages gtk)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages python)
  #:use-module (gnu packages version-control)
  #:use-module ((roquix packages flutter) #:prefix sdk:)
  #:export (flutter-build-system))

(define* (lower name #:key inputs native-inputs (flutter sdk:flutter)
                (build-directory ".") #:allow-other-keys #:rest args)
  (define bundle
    (string-append build-directory "/build/linux/x64/release/bundle"))
  (define destination
    (string-append "lib/" ((@ (guix build utils) package-name->name+version) name)))
  (apply dart:lower name
         #:dart flutter
         #:inputs
         `(,@inputs
           ("bash-minimal" ,bash-minimal)
           ("gcc:lib" ,gcc "lib")
           ("glib" ,glib)
           ("gtk+" ,gtk+)
           ("libepoxy" ,libepoxy)
           ("fontconfig-minimal" ,fontconfig)
           ("mesa" ,mesa)
           ("zlib" ,zlib)
           ("xdg-utils" ,xdg-utils)
           ("gsettings-desktop-schemas" ,gsettings-desktop-schemas))
         #:native-inputs
         `(,@native-inputs
           ("gcc-toolchain" ,gcc-toolchain)
           ("binutils" ,binutils)
           ("git-minimal" ,git-minimal)
           ("which" ,which)
           ("util-linux" ,util-linux)
           ("python-minimal" ,python-minimal)
           ("cmake-minimal" ,cmake-minimal)
           ("ninja" ,ninja)
           ("patchelf" ,patchelf)
           ("pkg-config" ,pkg-config)
           ("xz" ,xz))
         (default-keyword-arguments
          (strip-keyword-arguments '(#:inputs #:native-inputs #:flutter) args)
          `(#:strip-binaries? #t
            #:modules ((roquix build flutter-build-system) (guix build utils))
            #:imported-modules ((roquix build flutter-build-system)
                                ,@dart:%dart-build-system-modules)
            #:phases (@ (roquix build flutter-build-system) %standard-phases)
            #:install-plan ((,bundle ,destination))
            #:build-command ("flutter" "build" "linux" "--release" "--no-pub")))))

(define flutter-build-system
  (build-system
    (name 'flutter)
    (description "Build system for Flutter Linux applications")
    (lower lower)))
