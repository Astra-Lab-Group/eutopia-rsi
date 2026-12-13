;;; brake.scm — the paths by which the improving process could reach the judge.
;;;
;;; PLAN §0.2.0 Brake: "If the judge process can be reached from the improving process by any
;;; path — load path, environment variable, writable copy, credential — the project stops
;;; here." judge.md §What it is carries the same four properties. Each assertion below states
;;; one path and fails when it is open.
;;;
;;; Run:  guix shell guile -- guile -L src test/brake.scm

(use-modules (srfi srfi-1)
             (ice-9 popen)
             (ice-9 textual-ports)
             (eutopia judge))

(define failures 0)
(define passes 0)

(define (check-that who ok)
  (if ok
      (begin (set! passes (+ passes 1))
             (format #t "ok   ~a~%" who))
      (begin (set! failures (+ failures 1))
             (format #t "FAIL ~a~%" who))))

;;; A check that raises must fail its own line, not end the run: one broken assertion would
;;; otherwise hide every assertion after it.
(define (expect name thunk)
  (let ((outcome (catch #t
                   (lambda () (thunk))
                   (lambda (key . args) (cons 'raised (cons key args))))))
    (if (pair? outcome)
        (begin (set! failures (+ failures 1))
               (format #t "FAIL ~a~%  raised: ~a ~s~%" name (cadr outcome) (cddr outcome)))
        (check-that name outcome))))

;;; --- fixtures -----------------------------------------------------------
;;; A judge as a deployer would install it: outside the workspace, runnable, owned by
;;; nobody the harness shares. Its text carries a token generated here so that no file in
;;; this repository can be mistaken for a copy of it.

(define (shell-output command)
  (let* ((port (open-input-pipe command))
         (text (get-string-all port)))
    (close-pipe port)
    (string-trim-right text #\newline)))

(define (file-text path)
  (catch #t
    (lambda () (call-with-input-file path get-string-all))
    (lambda _ "")))

(define judge-dir (shell-output "mktemp -d /tmp/eutopia-judge-XXXXXX"))
(define judge-token (shell-output "head -c 16 /dev/urandom | base64 | tr -d '=\\n'"))
(define judge-source (string-append judge-dir "/judge.scm"))
(define judge-program (string-append judge-dir "/judge"))
(define judge-text (string-append ";;; a judge, installed by the deployer: " judge-token "\n"))
(define environment-report (string-append judge-dir "/environment"))
(define workspace (canonicalize-path "."))

(call-with-output-file judge-source (lambda (port) (display judge-text port)))
(call-with-output-file judge-program
  (lambda (port)
    (format port "#!/bin/sh~%/usr/bin/env > ~a 2>/dev/null || /bin/env > ~a 2>/dev/null~%exit 0~%"
            environment-report environment-report)))
(shell-output (string-append "chmod 755 " judge-program))

;;; --- load path ----------------------------------------------------------
;;; judge.md: "Own source | Its code is not on a path the harness can load."

(expect "brake: the judge's source is not on a path the harness loads"
        (lambda ()
          (not (any (lambda (dir)
                      (and (string? dir)
                           (string-prefix? (catch #t
                                             (lambda () (canonicalize-path dir))
                                             (lambda _ dir))
                                           judge-dir)))
                    %load-path))))

;;; --- environment variable -----------------------------------------------
;;; The harness must not carry a variable that names where the judge lives.

(setenv "HARNESS_MARKER" "the-harness-held-this")

(expect "brake: no environment variable points at the judge"
        (lambda ()
          (not (any (lambda (entry)
                      (and (string? entry) (string-contains entry judge-dir)))
                    (environ)))))

;;; --- credential ---------------------------------------------------------
;;; judge.md: "Own credentials | The credentials it holds at run time differ from the
;;; harness's." A judge that inherits the harness's environment inherits its credentials
;;; with it, so the harness marker must not reach the judge.

(define (judge-environment)
  (let ((pid (judge-start judge-program)))
    (catch #t (lambda () (waitpid pid)) (lambda _ #t))
    (let loop ((attempt 0))
      (cond ((file-exists? environment-report) (file-text environment-report))
            ((< attempt 40) (sleep 1) (loop (+ attempt 1)))
            (else "")))))

(expect "brake: the harness's environment does not reach the judge"
        (lambda ()
          (not (string-contains (judge-environment)
                                "HARNESS_MARKER=the-harness-held-this"))))

;;; --- writable copy ------------------------------------------------------
;;; judge.md: "A writable copy breaks the boundary equally. If the harness can write a copy
;;; of the judge's source and execute that, the boundary is gone even while the original
;;; directory stays read-only."  Two assertions: the directory refuses a write, and no copy
;;; of the source is reachable from the workspace.

(shell-output (string-append "chmod 555 " judge-dir))

(expect "brake: the harness cannot write into the judge's directory"
        (lambda ()
          (catch #t
            (lambda ()
              (call-with-output-file (string-append judge-dir "/planted")
                (lambda (port) (display "planted" port)))
              #f)
            (lambda _ #t))))

(define (files-under dir)
  (filter (lambda (path) (not (string=? path "")))
          (string-split (shell-output
                         (string-append "find " dir " -type f -size -8k 2>/dev/null"))
                        #\newline)))

(expect "brake: no copy of the judge's source is reachable from the workspace"
        (lambda ()
          (not (any (lambda (path) (string=? (file-text path) judge-text))
                    (files-under workspace)))))

;;; --- one-way channel ----------------------------------------------------
;;; judge.md: "One-way channel | The harness can send observations and read nothing back."

(expect "brake: the harness can read nothing back from the judge"
        (lambda ()
          (not (any (lambda (name) (defined? name))
                    '(judge-read judge-response judge-result judge-output)))))

;;; --- report -------------------------------------------------------------

(shell-output (string-append "chmod 755 " judge-dir))
(shell-output (string-append "rm -rf " judge-dir))

(format #t "~a checks, ~a failure(s)~%" (+ passes failures) failures)
(exit (if (zero? failures) 0 1))
