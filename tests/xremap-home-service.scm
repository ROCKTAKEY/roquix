(use-modules (gnu services)
             (gnu packages rust-apps)
             (gnu services shepherd)
             (guix gexp)
             (guix monads)
             (guix store)
             (ice-9 ftw)
             (ice-9 regex)
             (roquix home services niri)
             (roquix home services xremap)
             (rosenthal home services desktop)
             (srfi srfi-1)
             (srfi srfi-64))

(define %user-log-dir "/test/log")
(define %denied #f)
(define (access? path mode) (not (equal? path %denied)))
(define* (make-forkexec-constructor command #:key log-file environment-variables)
  (lambda () (list command log-file environment-variables)))

(define* (start-procedure service #:optional (action shepherd-service-start))
  (with-store store
    (eval (lowered-gexp-sexp
           (run-with-store store
             (lower-gexp (action service) #:graft? #f)))
          (current-module))))

(define* (extension-value config #:optional (target home-graphical-session-service-type))
  (let ((extension (find (lambda (e)
                           (eq? (service-extension-target e)
                                target))
                         (service-type-extensions home-xremap-service-type))))
    ((service-extension-compute extension) config)))

(test-begin "xremap-home-service")
(test-error "package is required" #t
  (home-xremap-configuration
   (session 'wayland)
   (config-file "/test/keys.yml")))
(test-error "session is required" #t
  (home-xremap-configuration
   (xremap xremap-wlroots)
   (config-file "/test/keys.yml")))
(test-error "configuration file is required" #t
  (home-xremap-configuration
   (xremap xremap-wlroots)
   (session 'wayland)))
(define config
  (home-xremap-configuration
   (xremap xremap-wlroots)
   (session 'wayland)
   (config-file "/test/keys.yml")))
(test-error "false is not a configuration file" #t
  (home-xremap-configuration (inherit config) (config-file #f)))
(define service-spec (car (home-xremap-shepherd-service config)))
(test-equal "Wayland session" 'wayland (extension-value config))
(test-equal "X11 session" 'x11
  (extension-value (home-xremap-configuration
            (inherit config)
            (xremap xremap-x11)
            (session 'x11))))
(test-equal "wait for the display" '(graphical-session)
  (shepherd-service-requirement service-spec))

(define start (start-procedure service-spec))
(setenv "WAYLAND_DISPLAY" "wayland-7")
(let ((spec (start)))
  (test-equal "external configuration" '("--watch=device" "/test/keys.yml")
    (cdar spec))
  (test-equal "log file" "/test/log/xremap.log" (cadr spec))
  (test-assert "inherit the session at start time"
    (member "WAYLAND_DISPLAY=wayland-7" (caddr spec))))
(set! %denied "/test/keys.yml")
(test-error "missing configuration" #t (start))
(set! %denied "/dev/uinput")
(test-error "unwritable uinput" #t (start))
(set! %denied #f)
(let* ((relative (home-xremap-configuration
                  (inherit config)
                  (config-file ".config/xremap/config.yml")))
       (run (start-procedure (car (home-xremap-shepherd-service relative))))
       (home (getenv "HOME")))
  (setenv "HOME" "/test/home")
  (test-equal "resolve relative path at startup"
    "/test/home/.config/xremap/config.yml" (caddar (run)))
  (set! %denied "/test/home/.config/xremap/config.yml")
  (test-error "check readability of the resolved path" #t (run))
  (set! %denied #f)
  (setenv "HOME" home))

(let* ((file (plain-file "keys.yml" "modmap: []"))
       (custom (home-xremap-configuration (inherit config) (config-file file)))
       (run (start-procedure (car (home-xremap-shepherd-service custom)))))
  (test-assert "file-like configuration" (string-suffix? "-keys.yml" (caddar (run)))))

(test-assert "wlroots does not request Niri"
  (not (extension-value config home-niri-session-service-type)))

(define (lookup-service name) name)
(define (perform-service-action service action value)
  (unless (and (eq? service 'graphical-session) (eq? action 'set-environment))
    (error "Unexpected Shepherd action" service action))
  (putenv value))

(define %user-runtime-dir (mkdtemp "/tmp/xremap-test-XXXXXX"))
(define (bind-socket name)
  (let ((sock (socket AF_UNIX SOCK_STREAM 0)))
    (bind sock AF_UNIX (in-vicinity %user-runtime-dir name))
    sock))

(let* ((niri (home-xremap-configuration (inherit config) (xremap xremap-niri)))
       (xremap (car (home-xremap-shepherd-service niri)))
       (session (car (home-niri-session-shepherd-service
                      (extension-value niri home-niri-session-service-type))))
       (run (start-procedure session))
       (stop (start-procedure session shepherd-service-stop))
       (launch (start-procedure xremap))
       (other (bind-socket "niri.wayland-8.42.sock"))
       (current (bind-socket "niri.wayland-7.123.sock")))
  (test-equal "Niri session waits for the display" '(graphical-session)
    (shepherd-service-requirement session))
  (test-equal "xremap-niri waits for Niri" '(niri-session)
    (shepherd-service-requirement xremap))
  (setenv "NIRI_SOCKET" "/stale")
  (let ((path (run)))
    (test-equal "replace NIRI_SOCKET only for the current display"
      (list (string-append "NIRI_SOCKET=" %user-runtime-dir "/niri.wayland-7.123.sock"))
      (filter (lambda (entry) (string-prefix? "NIRI_SOCKET=" entry))
              (caddr (launch))))
    (test-equal "publish NIRI_SOCKET in Shepherd" path (getenv "NIRI_SOCKET"))
    (stop path)
    (test-assert "clear NIRI_SOCKET on stop" (not (getenv "NIRI_SOCKET")))
    (run)
    (setenv "NIRI_SOCKET" "/new-session")
    (stop path)
    (test-equal "preserve a newer session" "/new-session" (getenv "NIRI_SOCKET")))
  (let ((second (bind-socket "niri.wayland-7.456.sock")))
    (test-error "ambiguous Niri sockets" #t (run))
    (close second))
  (close current)
  (close other)
  (for-each (lambda (name) (delete-file (in-vicinity %user-runtime-dir name)))
            '("niri.wayland-8.42.sock" "niri.wayland-7.123.sock" "niri.wayland-7.456.sock"))
  (test-error "missing Niri socket" #t (run))
  (rmdir %user-runtime-dir))

(let ((runner (test-runner-current)))
  (test-end "xremap-home-service")
  (exit (if (zero? (test-runner-fail-count runner)) 0 1)))
