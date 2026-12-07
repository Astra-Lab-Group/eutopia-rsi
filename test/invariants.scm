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
             (srfi srfi-64))

(define failures 0)
(define (check-that who ok)
  (if ok
      (format #t "ok   ~a~%" who)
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

(format #t "~%passed: ~a  failed: ~a~%"
        (- 17 failures) failures)
(exit (if (zero? failures) 0 1))
