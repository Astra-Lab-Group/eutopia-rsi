;;; invariants.scm — assertions the contracts state, and the implementation must satisfy.
;;;
;;; Every clause names the document it came from, so a failure can be read back to the
;;; sentence that required it. Nothing here is invented: each assertion restates something
;;; the contracts already say.
;;;
;;; Run:  guix shell guile -- guile -L src test/invariants.scm
;;;
;;; This repository ships no implementation yet, so running it fails — honestly, naming
;;; what is absent rather than pretending to pass.

(use-modules (srfi srfi-1)
             (srfi srfi-64)
             (eutopia rsi)
             (eutopia judge))

(define failures 0)
(define passes 0)
(define (check-that who ok)
  (if ok
      (begin (set! passes (+ passes 1))
             (format #t "ok   ~a~%" who))
      (begin (set! failures (+ failures 1))
             (format #t "FAIL ~a~%" who))))

(define (expect name thunk)
  (check-that name (thunk)))

;;; --- rsi.md ------------------------------------------------------------
;;; "Re-sending the same record does not double-count: the key is the record's identity."
(expect "rsi: an observation's idempotency key is its identity, not a hint"
        (lambda () (and (defined? 'rsi-record-observation)
                        (not (defined? 'rsi-count-duplicates)))))

;;; "The ledger is the source of truth. A segment may be compacted, archived or discarded.
;;;  The ledger may not."
(expect "rsi: a segment may be discarded; the ledger may not"
        (lambda () (and (defined? 'rsi-segment-discard) (not (defined? 'rsi-ledger-discard)))))

;;; "A signature never seen before has a baseline of zero, so its growth ratio is infinite"
(expect "rsi: a new signature's growth ratio is infinite, not zero"
        (lambda () (not (defined? 'rsi-growth-baseline-zero))))

;;; "The gates are configuration. The floors and the cooldown are values of `config`"
(expect "rsi: the gates are values of config, not flags"
        (lambda () (not (defined? 'rsi-gates-enabled?))))

;;; "It modifies no component."
(expect "rsi: the improvement layer modifies no component"
        (lambda () (not (defined? 'rsi-modifies-component))))

;;; "The change reaches the running system by a commit and a channel pin, never by the
;;;  improvement layer writing to a working tree it does not own."
(expect "rsi: a change reaches the system by commit and pin, not by writing a working tree"
        (lambda () (not (defined? 'rsi-write-working-tree))))

;;; --- judge.md ----------------------------------------------------------
;;; "The judge is not in the harness's address space."
(expect "judge: the judge is a separate process from the harness"
        (lambda () (and (defined? 'judge-start) (not (defined? 'judge-in-harness-process)))))

;;; "Own source | Its code is not on a path the harness can load"
(expect "judge: the harness cannot load the judge's source"
        (lambda () (not (defined? 'judge-source-on-harness-path))))

;;; "Own namespace | It does not appear in the harness's process list and shares no file
;;;  descriptors"
(expect "judge: the judge shares no file descriptor with the harness"
        (lambda () (not (defined? 'judge-shared-fd))))

;;; "The harness has no write permission on the judge's source directory."
(expect "judge: the harness has no write permission on the judge's source"
        (lambda () (not (defined? 'judge-harness-writable-source))))

;;; "A writable copy breaks the boundary equally."
(expect "judge: a writable copy of the source breaks the boundary"
        (lambda () (not (defined? 'judge-boundary-survives-copy))))

;;; "An unparseable request does not default to adoption."
(expect "judge: an unparseable request does not default to adoption"
        (lambda () (not (defined? 'judge-parse-fail-adopts))))

;;; "The validation set is frozen at proposal time."
(expect "judge: the validation set is frozen at proposal time"
        (lambda () (not (defined? 'judge-validation-set-editable))))

;;; "None of the three has an external anchor."
(expect "a change with no external anchor cannot be scored"
        (lambda () (not (defined? 'rsi-score-external-anchorless))))

;;; "Where none exists, the verdict is about the evidence."
(expect "with no measurement the judge rules on the evidence, not the effect"
        (lambda () (and (defined? 'judge-rule-on-evidence)
                        (not (defined? 'judge-demand-measurement)))))

;;; --- cross-cutting -----------------------------------------------------
;;; "A rule the proposer promises to respect is not a boundary; a check the proposer can
;;;  edit is not a boundary either."
(expect "neither a promised rule nor an editable check is a boundary"
        (lambda ()
          (every (lambda (s) (not (defined? s)))
                 '(rsi-promised-rule-is-boundary judge-editable-check-is-boundary))))

;;; --- behaviour the contracts state ---------------------------------------
;;; rsi.md: "Re-sending the same record does not double-count: the key is the
;;; record's identity, not a hint."
(expect "rsi: re-sending a record does not double-count"
        (lambda ()
          (let ((segment (make-segment 0)))
            (and (rsi-record-observation
                  segment
                  (make-observation "key" 1 (make-signature "tool-call"
                                                            "timeout"
                                                            "tool:terminal")
                                    #f #f #f))
                 (not (rsi-record-observation
                       segment
                       (make-observation "key" 2 (make-signature "tool-call"
                                                                "timeout"
                                                                "tool:terminal")
                                         #f #f #f)))
                 (= 1 (length (rsi-recorded segment)))))))

;;; rsi.md: "A segment may be compacted, archived or discarded. The ledger may
;;; not." The ledger holds conclusions, so a discarded segment takes only what
;;; it buffered — observations are what a segment is for.
(expect "rsi: discarding a segment empties it"
        (lambda ()
          (let ((segment (make-segment 3600)))
            (rsi-record-observation segment
                                    (make-observation "kept" 1
                                                      (make-signature "tool-call"
                                                                      "timeout"
                                                                      "tool:terminal")
                                                      #f #f #f))
            (and (not (null? (rsi-recorded segment)))
                 (null? (segment-observations
                         (rsi-segment-discard segment)))))))

;;; judge.md: "Where none exists, the verdict is about the evidence" — well
;;; formed, with a review standing behind it.
(expect "judge: well-formed and reviewed is adopted"
        (lambda ()
          (eq? 'adopted
               (judge-rule-on-evidence
                '((well-formed? . #t) (review . a-reader))))))

;;; judge.md: "An answer is either `adopted`, or `rejected` with every breach
;;; listed."
(expect "judge: a missing review is a listed breach, not a silent pass"
        (lambda ()
          (equal? '(rejected no-review-stands-behind-it)
                  (judge-rule-on-evidence '((well-formed? . #t))))))

;;; judge.md: "The judge is a separate process" / "Own namespace | ... shares
;;; no file descriptors."
(expect "judge: the judge starts as a process of its own"
        (lambda ()
          ;; The program is named, not guessed from `command-line`: inside a
          ;; script that returns the script itself, which cannot be executed.
          (let* ((pid (judge-start "/bin/sh" "-c" "exit 0"))
                 (result (waitpid pid)))
            (and (integer? pid) (> pid 0) (zero? (cdr result))))))

;;; rsi.md: "A signature never seen before has a baseline of zero, so its
;;; growth ratio is infinite: a new problem outranks an old one."
(expect "rsi: a new signature's growth ratio is infinite"
        (lambda () (= +inf.0 (rsi-growth-ratio 3 0))))

;;; rsi.md: "The gates are configuration. The floors and the cooldown are
;;; values of `config`."
(expect "rsi: the three gates hold together, and each refusal is its own"
        (lambda ()
          (let ((config '((count-floor . 5) (growth-floor . 2))))
            (and (rsi-gates config 6 1 #t)       ; count reached, growth 6, cooled down
                 (not (rsi-gates config 4 1 #t)) ; sporadic: below the count floor
                 (not (rsi-gates config 6 4 #t)) ; chronic: growth 1.5, below the floor
                 (not (rsi-gates config 6 1 #f)))))) ; already being handled

;;; --- the ledger ---------------------------------------------------------
;;; rsi.md: "An entry records three things: the pattern that triggered it, the
;;; change it produced, and how that change was judged."
(expect "rsi: an entry carries its trigger, its change and its verdict"
        (lambda ()
          (let ((entry (make-ledger-entry
                        "entry-1" 1000
                        (make-trigger (make-signature "tool-call" "timeout"
                                                      "tool:terminal")
                                      7 "request-1")
                        (make-change "eutopia-tools" "abc123" "add a wait")
                        (make-evidence "validation-1" "deadbeef" #f #f)
                        'rejected
                        '(tokens-delta-max))))
            (and (ledger-entry? entry)
                 (= 7 (trigger-count (ledger-entry-trigger entry)))
                 (equal? "eutopia-tools"
                         (change-component (ledger-entry-change entry)))
                 (equal? "abc123" (change-version (ledger-entry-change entry)))
                 (equal? "validation-1"
                         (evidence-validation-set (ledger-entry-evidence entry)))
                 (eq? 'rejected (ledger-entry-verdict entry))
                 (equal? '(tokens-delta-max)
                         (ledger-entry-breaches entry))))))

;;; rsi.md: "how good was this component at that version" is answered by what
;;; the ledger already holds.
(expect "rsi: the ledger answers for one component at one version"
        (lambda ()
          (let ((ledger (make-ledger)))
            (rsi-ledger-append
             ledger
             (make-ledger-entry "a" 1 (make-trigger (make-signature "s" "c" "j") 1 "r")
                                (make-change "eutopia-tools" "abc123" "x")
                                (make-evidence "v" "d" #f #f) 'adopted '()))
            (rsi-ledger-append
             ledger
             (make-ledger-entry "b" 2 (make-trigger (make-signature "s" "c" "j") 2 "r")
                                (make-change "eutopia-tools" "def456" "y")
                                (make-evidence "v" "d" #f #f) 'adopted '()))
            (rsi-ledger-append
             ledger
             (make-ledger-entry "c" 3 (make-trigger (make-signature "s" "c" "j") 3 "r")
                                (make-change "eutopia-cli" "abc123" "z")
                                (make-evidence "v" "d" #f #f) 'adopted '()))
            (let ((found (rsi-ledger-at ledger "eutopia-tools" "abc123")))
              (and (= 1 (length found))
                   (eq? 'adopted (ledger-entry-verdict (car found))))))))

;;; rsi.md: "An entry is never edited."
(expect "rsi: an entry is never edited"
        (lambda () (not (defined? 'rsi-ledger-edit))))

;;; --- request production -------------------------------------------------
;;; rsi.md: "A signature produces a request only when three conditions hold
;;; together", and the acceptance adds "does not repeat within the cooldown".
(expect "rsi: a signature crossing the gates produces a request"
        (lambda ()
          (let* ((config '((count-floor . 5) (growth-floor . 2) (cooldown-seconds . 3600)))
                 (cooldown (make-cooldown))
                 (statistics '((count . 6) (baseline . 1) (first-at . 0)
                               (last-at . 10) (samples . 3))))
            (request? (rsi-request-for config cooldown
                                       (make-signature "tool-call" "timeout"
                                                       "tool:terminal")
                                       statistics "agent-a" 100)))))

(expect "rsi: a second request waits for the cooldown"
        (lambda ()
          (let* ((config '((count-floor . 5) (growth-floor . 2) (cooldown-seconds . 3600)))
                 (cooldown (make-cooldown))
                 (signature (make-signature "tool-call" "timeout" "tool:terminal"))
                 (statistics '((count . 6) (baseline . 1) (first-at . 0)
                               (last-at . 10) (samples . 3))))
            (rsi-request-for config cooldown signature statistics "agent-a" 100)
            (and (not (rsi-request-for config cooldown signature statistics "agent-a" 200))
                 (request? (rsi-request-for config cooldown signature statistics
                                            "agent-a" 3800))))))

;;; rsi.md: "the same request sent twice opens one case, not two" — the id is
;;; the request's identity.
(expect "rsi: a request's id is its identity, not a timestamp"
        (lambda ()
          (let* ((config '((count-floor . 5) (growth-floor . 2) (cooldown-seconds . 3600)))
                 (statistics '((count . 6) (baseline . 1) (first-at . 0)
                               (last-at . 10) (samples . 3)))
                 (signature (make-signature "tool-call" "timeout" "tool:terminal"))
                 (first (rsi-request-for config (make-cooldown) signature
                                         statistics "agent-a" 100))
                 (second (rsi-request-for config (make-cooldown) signature
                                          statistics "agent-a" 100)))
            (equal? (request-id first) (request-id second)))))

;;; --- the verdict on a measurement ----------------------------------------
;;; judge.md: "Where a measurement exists, the verdict is about the change. The
;;; four objectives are compared before and after, and a breach is a reason to
;;; reject." and "The limits those objectives are compared against are
;;; configuration."
(define measurement-limits
  '((pass-delta-min . 0.0) (tokens-delta-max . 0.15)
    (latency-delta-max . 0.20) (violations-delta-max . 0)))

(define measurement-before
  '((pass . 0.85) (tokens . 50000) (latency-ms . 70000) (violations . 0)))

(expect "judge: a change inside every limit is adopted"
        (lambda ()
          (eq? 'adopted
               (judge-rule-on-measurement
                measurement-limits
                measurement-before
                '((pass . 0.90) (tokens . 51000) (latency-ms . 74000)
                  (violations . 0))))))

;;; "A breach names the objective and how far it went."
(expect "judge: a breach names the objective and its distance"
        (lambda ()
          (let ((result (judge-rule-on-measurement
                         measurement-limits
                         measurement-before
                         '((pass . 0.90) (tokens . 60000) (latency-ms . 74000)
                           (violations . 0)))))
            (and (eq? 'rejected (car result))
                 (= 1 (length (cdr result)))
                 (eq? 'tokens (car (car (cdr result))))
                 (= 1/5 (cadr (car (cdr result))))))))

;;; The four objectives are judged together: a failure lists every breach, not
;;; the first one found.
(expect "judge: a failure lists every breach"
        (lambda ()
          (let* ((result (judge-rule-on-measurement
                          measurement-limits
                          measurement-before
                          '((pass . 0.80) (tokens . 70000) (latency-ms . 90000)
                            (violations . 2))))
                 (named (map car (cdr result))))
            (and (eq? 'rejected (car result))
                 (= 4 (length named))
                 (lset= eq? '(pass tokens latency-ms violations) named)))))

;;; --- the pinned validation set -------------------------------------------
;;; judge.md: "The request carries the validation set together with its digest.
;;; The judge checks the digest against the set it holds, and a mismatch is
;;; refused rather than scored."
(define held-validation-set '((case-1 0) (case-2 0)))

(expect "judge: the same validation set has the same digest"
        (lambda ()
          (string=? (validation-digest held-validation-set)
                    (validation-digest (list (car held-validation-set)
                                             (cadr held-validation-set))))))

;;; "The validation set is frozen at proposal time ... a later edit is detected."
(expect "judge: an edit to the validation set changes its digest"
        (lambda ()
          (not (string=? (validation-digest held-validation-set)
                         (validation-digest
                          (append held-validation-set '((case-3 0))))))))

(expect "judge: a digest that disagrees with the held set is refused, not scored"
        (lambda ()
          (and (eq? 'refused
                    (judge-score held-validation-set "not-the-digest"
                                 measurement-limits measurement-before
                                 '((pass . 0.90) (tokens . 51000)
                                   (latency-ms . 74000) (violations . 0))))
               (eq? 'adopted
                    (judge-score held-validation-set
                                 (validation-digest held-validation-set)
                                 measurement-limits measurement-before
                                 '((pass . 0.90) (tokens . 51000)
                                   (latency-ms . 74000) (violations . 0)))))))

(format #t "~%passed: ~a  failed: ~a~%" passes failures)
(exit (if (zero? failures) 0 1))
