(define-module (roquix build-system container-launcher)
  #:use-module (guix build-system)
  #:use-module (guix build-system trivial)
  #:use-module (guix gexp)
  #:use-module (guix modules)
  #:use-module (guix packages)
  #:use-module (guix profiles)
  #:use-module (ice-9 match)
  #:use-module (srfi srfi-13)
  #:use-module (gnu packages package-management)
  #:use-module (gnu packages freedesktop)
  #:use-module ((gnu packages glib) #:select (xdg-dbus-proxy glib))
  #:use-module ((gnu packages virtualization) #:select (bubblewrap))
  #:use-module (gnu packages pulseaudio)
  #:use-module (gnu packages containers)
  #:use-module (gnu packages linux)
  #:use-module (roquix build container-launcher)
  #:use-module (roquix build desktop-container)
  #:use-module (roquix build desktop-network)
  #:use-module (roquix build desktop-temporary)
  #:export (container-launcher-build-system))

;; A wrapper package keeps the payload outside its own output, allowing a
;; profile containing the payload to be built without a self dependency.

(define (runtime-input->manifest-item input)
  (match input
    ((_ (? package? package)) package)
    ((_ (? package? package) output) (list package output))
    (_ (error "container launcher inputs must be packages" input))))

(define* (lower name
                #:key payload (payload-output "out") executable (additional-executables '())
                native-messaging-connector
                (preserve-environment '()) (set-environment '())
                (share '()) (expose '())
                (network? #f) (emulate-fhs? #f) (no-cwd? #t)
                desktop-application (desktop-audio? #f) (desktop-network? #f)
                (desktop-portals '())
                (desktop-temporary-directory "/var/tmp")
                source inputs native-inputs outputs system target
                #:allow-other-keys)
  (unless (package? payload)
    (error "container launcher payload must be a package" payload))
  (unless (and (string? payload-output)
               (not (string-null? payload-output)))
    (error "container launcher payload output must be a name" payload-output))
  (unless (and (string? executable)
               (not (string-null? executable))
               (not (string-index executable #\/)))
    (error "container launcher executable must be a file name" executable))
  (for-each (lambda (entry)
              (unless (and (string? entry) (not (string-null? entry))
                           (not (string-index entry #\/)))
                (error "invalid additional executable" entry)))
            additional-executables)
  (when source
    (error "container launcher takes its files from the payload package" source))
  (when target
    (error "cross-building a container launcher is unsupported" target))
  (for-each (lambda (name value)
              (unless (boolean? value)
                (error "container launcher option must be boolean" name value)))
            '(network? emulate-fhs? no-cwd? desktop-audio? desktop-network?)
            (list network? emulate-fhs? no-cwd? desktop-audio? desktop-network?))

  (when (and (or desktop-audio? desktop-network? (not (null? desktop-portals))) (not desktop-application))
    (error "desktop audio, networking and portals require a desktop application"))
  (when (and network? desktop-network?)
    (error "host network sharing conflicts with private desktop networking"))

  (when desktop-application
    (parse-desktop-application desktop-application)
    (parse-temporary-base desktop-temporary-directory))

  ;; Parse package configuration before lowering it to a derivation.
  (container-command-arguments
   "/manifest.scm" executable
   #:preserve-environment preserve-environment
   #:set-environment
   (map (match-lambda
          ((name . (? file-like? value)) (cons name "/store/environment-value"))
          (entry entry))
        set-environment)
   #:share share #:expose expose
   #:network? network? #:emulate-fhs? emulate-fhs? #:no-cwd? no-cwd?
   #:getenv (lambda (_) "/runtime"))

  (let* ((portal-rules (portal-proxy-rules desktop-portals))
         (documents? (portal-uses-documents? desktop-portals))
         (modules
          (source-module-closure
           '((roquix build container-launcher)
             (roquix build desktop-container)
             (roquix build desktop-network)
             (guix build utils))
           #:select? (lambda (module) (memq (car module) '(guix roquix)))))
         (network-child
          (and desktop-network?
               (program-file
                "desktop-network-child"
                (with-imported-modules modules
                  #~(begin
                      (use-modules (roquix build desktop-network))
                      (run-network-child (cadr (command-line))
                                         (cddr (command-line))))))))
         (runtime-profile
          (profile
            (content (packages->manifest
                      (cons (list payload payload-output)
                            (map runtime-input->manifest-item inputs))))))
         (runtime-manifest
          (scheme-file "container-manifest.scm"
                       #~((@ (guix profiles) profile-manifest) #$runtime-profile)))
         (make-launcher
          (lambda (executable)
           (program-file
            executable
            (with-imported-modules
             modules
             #~(begin
                 (use-modules (roquix build container-launcher)
                              (roquix build desktop-container)
                              (roquix build desktop-network))
                 (let ((guix #$(file-append guix "/bin/guix")))
                   (define (launch desktop)
                     (let ((command
                            (container-command-arguments
                             #$runtime-manifest #$executable
                             #:preserve-environment
                             '#$(sexp->gexp preserve-environment)
                             #:set-environment
                             (append
                              (if desktop (desktop-runtime-environment desktop) '())
                              (list #$@(map (match-lambda
                                             ((name . value)
                                              #~(cons #$name #$value)))
                                           set-environment)))
                             #:share
                             (append (if desktop (desktop-runtime-share desktop) '())
                                     '#$(sexp->gexp share))
                             #:expose
                             (append (if desktop (desktop-runtime-expose desktop) '())
                                     '#$(sexp->gexp expose))
                             #:network? #$(or network? desktop-network?)
                             #:emulate-fhs? #$emulate-fhs?
                             #:no-cwd? #$no-cwd?
                             #:private-session-bus? (and desktop #$(null? portal-rules))
                             #:arguments
                             (append (if desktop (desktop-runtime-arguments desktop) '())
                                     (cdr (command-line))))))
                       (if desktop
                           (if #$desktop-network?
                               (run-desktop-network
                                (desktop-runtime-network desktop) (cons guix command)
                                #$(and desktop-network?
                                       (file-append util-linux "/bin/unshare"))
                                #$(and desktop-network?
                                       (file-append slirp4netns "/bin/slirp4netns"))
                                #$network-child)
                               (run-desktop-command (cons guix command)))
                           (apply execl guix guix command))))
                   (seal-inherited-file-descriptors)
                   (if #$desktop-application
                       (catch 'desktop-interrupted
                         (lambda ()
                           (let ((status
                                  (call-with-private-desktop-runtime
                                   (parse-desktop-application #$desktop-application)
                                   #$(and desktop-application
                                          (file-append weston "/bin/weston"))
                                   launch
                                   #:portal-tools
                                   #$(and (pair? portal-rules)
                                          #~(list #$(file-append xdg-dbus-proxy "/bin/xdg-dbus-proxy")
                                                 #$(file-append bubblewrap "/bin/bwrap")
                                                 #$(and documents? #~(string-append #$glib:bin "/bin/gdbus"))
                                                 '#$(sexp->gexp portal-rules)
                                                 #$(and (memq 'Usb desktop-portals) #t)
                                                 #$(or network? desktop-network?)))
                                   #:audio-daemon
                                   #$(and desktop-audio?
                                          (file-append pulseaudio "/bin/pulseaudio"))
                                   #:temporary-directory #$desktop-temporary-directory
                                   #:network? #$desktop-network?)))
                             (exit (or (status:exit-val status)
                                       (+ 128 (status:term-sig status))))))
                         (lambda (key signal) (exit (+ 128 signal))))
                       (launch #f))))))))
         (commands (cons executable additional-executables))
         (launchers (map make-launcher commands))
         (builder
          #~(begin
              (use-modules (guix build utils)
                           (roquix build container-launcher))
              (let* ((out (assoc-ref %outputs "out"))
                     (payload (assoc-ref %build-inputs "payload"))
                     (bin (string-append out "/bin")))
                (mkdir-p bin)
                (for-each
                 (lambda (command launcher)
                   (unless (file-exists? (string-append payload "/bin/" command))
                     (error "payload executable does not exist" payload command))
                   (symlink launcher (string-append bin "/" command)))
                 '#$commands (list #$@launchers))
                (when #$native-messaging-connector
                  (for-each
                   (lambda (manifest)
                     (let ((target (string-append out (substring manifest
                                                               (string-length payload)))))
                       (mkdir-p (dirname target))
                       (copy-file manifest target)
                       (substitute* target
                         (((string-append "/usr/libexec/" #$native-messaging-connector))
                          (string-append bin "/" #$native-messaging-connector)))))
                   (filter (lambda (file) (string-contains file "/native-messaging-hosts/"))
                           (find-files payload "\\.json$"))))
                (install-desktop-metadata payload out #$executable)))))
    ((build-system-lower trivial-build-system)
     name
     #:source #f
     #:inputs `(("payload" ,payload ,payload-output)
                ("runtime-profile" ,runtime-profile)
                ,@(map (lambda (cmd launcher)
                         (list (if (string=? cmd executable)
                                   "launcher"
                                   (string-append "launcher-" cmd))
                               launcher))
                       commands launchers))
     #:native-inputs native-inputs
     #:outputs outputs
     #:system system
     #:target #f
     #:builder builder
     #:modules '((guix build utils)
                 (roquix build container-launcher)))))

(define container-launcher-build-system
  (build-system
    (name 'container-launcher)
    (description "Install a Guix container launcher for a package payload")
    (lower lower)))
