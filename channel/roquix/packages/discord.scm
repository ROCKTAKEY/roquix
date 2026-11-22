(define-module (roquix packages discord)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages cups)
  #:use-module (gnu packages fonts)
  #:use-module (gnu packages fontutils)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages gl)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages gtk)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages nss)
  #:use-module (gnu packages pulseaudio)
  #:use-module (gnu packages xdisorg)
  #:use-module (gnu packages xml)
  #:use-module (gnu packages xorg)
  #:use-module (guix build-system copy)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module ((nonguix licenses) #:prefix license:)
  #:use-module (roquix build-system container-launcher))

(define discord-bootstrap
  (package
    (name "discord-bootstrap")
    (version "1.0.170")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://stable.dl2.discordapp.net/distro/app/"
                           "stable/linux/x64/" version "/Discord.tar.gz"))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256
        (base32 "130ccrq1svj0kxzwfssd27np0qw28gn6qvy82ifb4wbhdv0ki7qj"))))
    (build-system copy-build-system)
    (arguments
     (list ;; The launcher supplies the ELF loader and libraries in its FHS profile.
           #:validate-runpath? #f
           #:strip-binaries? #f
           #:install-plan
           #~'(("discord" "bin/")
               ("updater_bootstrap" "libexec/discord/")
               ("discord.desktop" "share/applications/")
               ("discord.png" "share/pixmaps/"))
           #:phases
           #~(modify-phases %standard-phases
               (add-after 'unpack 'locate-bootstrap
                 (lambda _
                   (substitute* "discord"
                     (("bootstrap=/usr/share/\\$BOOTSTRAP_SUFFIX")
                      (string-append "bootstrap=" #$output
                                     "/libexec/discord/updater_bootstrap")))
                   (substitute* "discord.desktop"
                     (("^Path=/usr/bin") "")))))))
    (supported-systems '("x86_64-linux"))
    (home-page "https://discord.com/")
    (synopsis "Desktop client for Discord")
    (description "Discord provides voice, video and text chat.  The official
launcher downloads the desktop runtime into the user's configuration directory
on first launch.")
    (license (license:nonfree "https://discord.com/terms"))))

(define %discord-runtime-arguments
  (list #:payload discord-bootstrap
        #:executable "discord"
        ;; The downloaded Electron executable and its helpers use the
        ;; distribution loader path on every launch.
        #:profile-symlinks '("/lib64=lib" "/lib=lib" "/usr/lib=lib"
                          "/usr/bin=bin" "/usr/share=share"
                          "/etc/ssl/certs=etc/ssl/certs")
        #:set-environment '(("LD_LIBRARY_PATH" . "/lib:/lib/nss"))))

(define-public discord
  (package
    (inherit discord-bootstrap)
    (name "discord")
    (source #f)
    (build-system container-launcher-build-system)
    (arguments
     (append %discord-runtime-arguments
             (list #:network? #t
                   #:share '((environment "HOME") (environment "XDG_RUNTIME_DIR")
                             "/tmp" "/dev")
                   #:preserve-environment
                   '("DISPLAY" "WAYLAND_DISPLAY" "XAUTHORITY" "XDG_RUNTIME_DIR"
                     "DBUS_SESSION_BUS_ADDRESS" "PULSE_SERVER" "XDG_CONFIG_HOME"))))
    (inputs
     (list (list gcc "lib") bash coreutils glibc gtk+ nss nspr alsa-lib
           libx11 libxcb libxcomposite libxdamage libxext libxfixes libxrandr
           libxkbcommon libxtst mesa libdrm libglvnd cups dbus expat pulseaudio
           pipewire eudev fontconfig font-dejavu xdg-utils nss-certs))))

(define-public discord-container
  (package
    (inherit discord)
    (name "discord-container")
    (arguments
     (append %discord-runtime-arguments
             (list #:desktop-application "discord"
                   #:desktop-network? #t
                   #:desktop-audio? #t)))
    (synopsis "Discord desktop client in an isolated Wayland session")
    (description
     "Run Discord with its own persistent home, a private Wayland display,
outbound network access and audio playback.  Discord downloads its runtime
into the private home on first launch.")))
