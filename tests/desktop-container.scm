(use-modules (roquix build desktop-container)
             (guix build utils)
             ((guix utils) #:select (with-environment-variables))
             ((guix build syscalls) #:select (mkdtemp!))
             (srfi srfi-64))

(test-begin "desktop-container")

(for-each
 (lambda (cookie)
   (with-environment-variables `(("PULSE_COOKIE" ,cookie))
     (test-equal (if cookie "playback inherits the host cookie path"
                     "playback leaves an unset cookie unset")
       (if cookie (list (string-append "PULSE_COOKIE=" cookie)) '())
       (filter (lambda (entry) (string-prefix? "PULSE_COOKIE=" entry))
               ((@@ (roquix build desktop-container) playback-daemon-environment)
                "/run/test-playback")))))
 (list #f "/test directory/host-cookie"))

(define public-interfaces
  '(Account Background Camera Clipboard Documents Email FileChooser
    FileTransfer GlobalShortcuts Inhibit InputCapture Location MemoryMonitor
    NetworkMonitor Notification OpenURI PowerProfileMonitor Print ProxyResolver
    RemoteDesktop ScreenCast Screenshot Secret Settings Trash Usb Wallpaper
    experimental.Credential))

;; The echo services answer every method. Only the proxy can deny a call.
(let ((probe (string-append (dirname (current-filename)) "/fixtures/portal-policy.sh")))
  (for-each
   (lambda (permissions)
     (test-assert (format #f "bus access with portal permissions ~s" permissions)
       (zero? (apply system* "dbus-run-session" "--" "sh" probe
                     (string-join (map symbol->string permissions))
                     (string-join (map symbol->string public-interfaces))
                     (portal-proxy-rules permissions)))))
   (append (list '() '(Documents FileTransfer) public-interfaces)
           (map list public-interfaces))))

(test-error "unknown portal permissions are rejected" #t
  (portal-proxy-rules '(FileChooser typo)))

(test-error "portal permissions must be a list" #t
  (portal-proxy-rules #t))

;; The portal sees the proxy's PID namespace. GameMode and Realtime need
;; the payload's namespace to resolve the process and thread IDs it supplies.
(for-each
 (lambda (interface)
   (test-error (format #f "~a needs the payload PID namespace" interface) #t
     (portal-proxy-rules (list interface))))
 '(GameMode Realtime))

(test-error "the host-only registry is outside the app interface list" #t
  (portal-proxy-rules '(Registry)))

(test-error "application IDs cannot escape their state directory" #t
  (parse-desktop-application "../other-application"))

(let* ((root (mkdtemp! "/tmp/roquix-desktop-policy-XXXXXX"))
       (host-home (string-append root "/home"))
       (host-runtime (string-append root "/runtime"))
       (host-state (string-append root "/state"))
       (wayland (string-append host-runtime "/wayland-test"))
       (state (string-append host-state "/roquix/containers/test-app"))
       (endpoint (socket AF_UNIX SOCK_STREAM 0))
       (application (parse-desktop-application "test-app")))
  (mkdir-p host-home)
  (mkdir-p host-runtime)
  (bind endpoint AF_UNIX wayland)
  (test-assert "playback accepts a local socket owned by the current user"
    (parse-playback-endpoint (string-append "unix:" wayland)))
  (test-error "playback cannot use a TCP endpoint" #t
    (parse-playback-endpoint "tcp:localhost:4713"))
  (test-error "playback cannot connect to another user's socket" #t
    (parse-playback-endpoint (string-append "unix:" wayland)
                             #:uid (+ 1 (getuid))))
  (define (host-environment name)
    (assoc-ref `(("XDG_STATE_HOME" . ,host-state)
                 ("XDG_RUNTIME_DIR" . ,host-runtime)
                 ("WAYLAND_DISPLAY" . "wayland-test")
                 ("DBUS_SESSION_BUS_ADDRESS" . "unix:path=/host/session-bus")
                 ("DISPLAY" . ":0")
                 ("PULSE_SERVER" . "unix:/host/audio")
                 ("XDG_CONFIG_HOME" . "/host/config"))
               name))
  (let ((runtime (prepare-desktop-runtime application
                                          #:getenv host-environment
                                          #:home-directory host-home)))
    (test-equal "only application state is shared read-write"
      (list (cons state host-home)) (desktop-runtime-share runtime))
    (test-equal "only the selected display socket is exposed"
      (list (cons wayland (string-append "/run/user/"
                                         (number->string (getuid))
                                         "/wayland-0")))
      (desktop-runtime-expose runtime))
    (test-equal "host session credentials and paths never enter the environment"
      '("XDG_RUNTIME_DIR" "WAYLAND_DISPLAY")
      (map car (desktop-runtime-environment runtime)))
    (test-equal "private state is accessible only by its owner"
      #o700 (logand (stat:perms (stat state)) #o777))
    (test-assert "Electron uses Wayland without disabling its sandbox"
      (and (member "--ozone-platform=wayland" (desktop-runtime-arguments runtime))
           (not (member "--no-sandbox" (desktop-runtime-arguments runtime))))))
  (test-error "missing Wayland cannot silently fall back to host X11" #t
    (prepare-desktop-runtime application #:home-directory host-home
                             #:getenv (lambda (_) #f)))
  (test-error "display traversal cannot select another host runtime socket" #t
    (prepare-desktop-runtime application #:home-directory host-home
                             #:getenv (lambda (name)
                                        (if (string=? name "WAYLAND_DISPLAY")
                                            "../bus"
                                            (host-environment name)))))
  (rmdir state)
  (symlink host-home state)
  (test-error "state-root symlinks cannot redirect host preparation" #t
    (prepare-desktop-runtime application #:getenv host-environment
                             #:home-directory host-home))
  (close endpoint)
  (delete-file-recursively root))

(let ((runner (test-runner-current)))
  (test-end "desktop-container")
  (exit (if (zero? (test-runner-fail-count runner)) 0 1)))
