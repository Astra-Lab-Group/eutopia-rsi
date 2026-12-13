;;; acceptance.scm — the milestone's Acceptance block, as evidence.
;;;
;;; PLAN.md §0.2.0 states five conditions. Each block below quotes one verbatim and runs it
;;; end to end through the components, not through a stub: the point of this file is the join
;;; the per-component suites do not assert.
;;;
;;; Run:  guix shell -D -f guix.scm -- guile -L src test/acceptance.scm
;;; Exit status: 0 when every condition is met.

(use-modules (srfi srfi-1)
             (eutopia rsi)
             (eutopia judge))

(define met 0)
(define stated 0)

;;; A condition returns (met? . evidence). A condition that raises is not met: the run
;;; continues, so one broken condition cannot hide the rest.
(define (condition number text thunk)
  (set! stated (+ stated 1))
  (let ((result (catch #t thunk (lambda (key . args) (cons #f (format #f "raised: ~a" key))))))
    (when (car result) (set! met (+ met 1)))
    (format #t "~a ~a. ~a~%    ~a~%"
            (if (car result) "MET    " "NOT MET")
            number text (cdr result))
    (car result)))

;;; 1. "A failure is recorded as an observation with an idempotency key"
(condition 1 "A failure is recorded as an observation with an idempotency key"
  (lambda ()
    (let* ((signature (make-signature "tool-call" "timeout" "tool:terminal"))
           (segment (make-segment "2026-12-12T00"))
           (observation (make-observation "obs-1" 1000 signature 1200 "session-1" ""))
           (first (rsi-record-observation segment observation))
           (second (rsi-record-observation segment observation)))
      (cons (and first (not second) (= 1 (length (rsi-recorded segment))))
            (format #f "recorded ~a, re-sent ~a, segment holds ~a"
                    first second (length (rsi-recorded segment)))))))

;;; 2. "A signature crossing the threshold produces a request, and does not repeat within
;;;     the cooldown"
(condition 2 "A signature crossing the threshold produces a request, and not again within the cooldown"
  (lambda ()
    (let* ((config '((count-floor . 3) (growth-floor . 2) (cooldown-seconds . 600)))
           (cooldown (make-hash-table))
           (signature (make-signature "tool-call" "timeout" "tool:terminal"))
           (statistics '((count . 5) (baseline . 1)))
           (first (rsi-request-for config cooldown signature statistics "agent-a" 1000))
           (second (rsi-request-for config cooldown signature statistics "agent-a" 1200))
           (third (rsi-request-for config cooldown signature statistics "agent-a" 2000)))
      (cons (and (request? first) (not second) (request? third))
            (format #f "t=1000 request ~a, t=1200 request ~a (inside cooldown), t=2000 request ~a"
                    (and first #t) (and second #t) (and third #t))))))

;;; 3. "The validation set is pinned by hash at proposal time, and a later edit is detected"
(condition 3 "The validation set is pinned by hash at proposal time, and a later edit is detected"
  (lambda ()
    (let* ((validation '((case-a pass) (case-b fail)))
           (pinned (validation-digest validation))
           (limits '((pass-delta-min . 0.0) (tokens-delta-max . 0.1)
                     (latency-delta-max . 0.1) (violations-delta-max . 0)))
           (before '((pass . 0.9) (tokens . 1000) (latency-ms . 100) (violations . 0)))
           (after '((pass . 0.95) (tokens . 1000) (latency-ms . 100) (violations . 0)))
           (adopted (judge-score validation pinned limits before after))
           (edited (cons '(case-c pass) validation))
           (refused (judge-score edited pinned limits before after)))
      (cons (and (eq? adopted 'adopted) (eq? refused 'refused))
            (format #f "pinned ~a adopted the change; the edited set was ~a"
                    pinned refused)))))

;;; 4. "The four objectives (pass rate, tokens, latency, violations) are judged together,
;;;     and a failure lists every breach"
(condition 4 "The four objectives are judged together, and a failure lists every breach"
  (lambda ()
    (let* ((limits '((pass-delta-min . 0.0) (tokens-delta-max . 0.0)
                     (latency-delta-max . 0.0) (violations-delta-max . 0)))
           (before '((pass . 0.9) (tokens . 100) (latency-ms . 100) (violations . 0)))
           (after '((pass . 0.8) (tokens . 200) (latency-ms . 200) (violations . 3)))
           (verdict (judge-rule-on-measurement limits before after))
           (breaches (and (pair? verdict) (cdr verdict)))
           (named (and breaches (map car breaches))))
      (cons (and (eq? (car verdict) 'rejected)
                 (= 4 (length breaches))
                 (= 4 (length (delete-duplicates named))))
            (format #f "verdict ~a named ~a" (car verdict) named)))))

;;; 5. "The ledger reads back and answers \"how good was this component at that version\""
(condition 5 "The ledger reads back and answers how good this component was at that version"
  (lambda ()
    (let* ((ledger (make-ledger))
           (change (make-change "eutopia-rsi" "0.2.0" "the brake"))
           (entry (make-ledger-entry "e-1" 1000 #f change #f 'rejected '(violations))))
      (rsi-ledger-append ledger entry)
      (let* ((found (rsi-ledger-at ledger "eutopia-rsi" "0.2.0"))
             (elsewhere (rsi-ledger-at ledger "eutopia-rsi" "0.1.0")))
        (cons (and (= 1 (length found))
                   (null? elsewhere)
                   (eq? (ledger-entry-verdict (car found)) 'rejected)
                   (equal? (ledger-entry-breaches (car found)) '(violations)))
              (format #f "the ledger returned ~a entr~a for 0.2.0 and ~a for 0.1.0, verdict ~a"
                      (length found) (if (= 1 (length found)) "y" "ies")
                      (length elsewhere) (and (pair? found) (ledger-entry-verdict (car found)))))))))

(format #t "~%~a/~a conditions met~%" met stated)
(exit (if (= met stated) 0 1))
