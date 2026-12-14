;; Run with pulseaudio, pactl and parec on PATH via
;; guix repl -L channel tests/desktop-microphone.scm.
(use-modules (guix build utils)
             (guix utils)
             (ice-9 popen)
             (json)
             (roquix build desktop-container)
             (roquix build desktop-process)
             (srfi srfi-1))

(define daemon (which "pulseaudio"))

(define (with-audio directory server name procedure)
  (let ((runtime ((@@ (roquix build desktop-container) %desktop-runtime)
                  '() '() (list (cons "XDG_RUNTIME_DIR" directory)) '() #f)))
    (mkdir directory #o700)
    ((@@ (roquix build desktop-container) call-with-private-audio)
     (parse-desktop-application name) runtime (parse-playback-endpoint server)
     daemon directory #t
     (lambda (private)
       (procedure (string-append "unix:" (caar (desktop-runtime-expose private))))))))

(define (record server procedure)
  (call-with-child
   (list (which "parec") "--raw" "--server" server "--device=microphone" "/dev/null")
   #f (lambda (pid wait) (procedure))))

(define (recorders server)
  (let* ((port (open-pipe* OPEN_READ "pactl" "--server" server "--format=json"
                           "list" "source-outputs"))
         (streams (json->scm port)))
    (unless (zero? (close-pipe port))
      (error "failed to query host recording streams"))
    (vector->list streams)))

(define (check-recorders server expected)
  ;; Wait for both tunnels even when checking for an empty set of active
  ;; streams.  Otherwise the check could pass before either one connected.
  (wait-for-condition
   (lambda ()
     (let* ((streams (recorders server))
            (active (remove (lambda (stream) (assoc-ref stream "corked")) streams))
            (names (map (lambda (stream)
                          (assoc-ref (assoc-ref stream "properties") "application.name"))
                        active)))
       (and (= 2 (length streams)) (equal? expected (sort names string<?)))))
   (format #f "active recording applications ~s" expected))
  (format #t "Active recording applications: ~s~%" expected))

(call-with-temporary-directory
 (lambda (root)
  (let* ((socket (string-append root "/native"))
         (server (string-append "unix:" socket))
         (config (string-append root "/host.pa")))
    (call-with-output-file config
      (lambda (port)
        (format port "load-module module-native-protocol-unix socket=~a auth-anonymous=1~%" socket)
        (display "load-module module-null-sink sink_name=speakers
load-module module-sine-source source_name=tone
set-default-source tone\n" port)))
    (call-with-child
     (list daemon "-nF" config "--daemonize=no" "--use-pid-file=no"
           "--exit-idle-time=-1" "--disable-shm=yes" "--enable-memfd=no")
     (list (string-append "HOME=" root) (string-append "XDG_RUNTIME_DIR=" root))
     (lambda (pid wait)
       (wait-for-ready wait (lambda () (file-exists? socket)) "test audio server")
       (with-audio (string-append root "/first") server "discord"
         (lambda (first)
           (with-audio (string-append root "/second") server "slack"
             (lambda (second)
               (check-recorders server '())
               (record second
                 (lambda ()
                   (record first
                     (lambda () (check-recorders server '("Discord" "Slack"))))
                   (check-recorders server '("Slack"))))
               (check-recorders server '()))))))))))
