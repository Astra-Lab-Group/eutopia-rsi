;;; rsi.scm — what an instance records, and what it decides to change.
;;;
;;; The contract is `docs/reference/rsi.md`. Every procedure restates a sentence
;;; of it; none of them decides whether a change is one, because that is the
;;; judge's work and the judge is a separate process.

(define-module (eutopia rsi)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-9)
  #:export (make-signature signature?
            signature-stage signature-category signature-subject
            make-observation observation?
            observation-key observation-timestamp observation-signature
            observation-duration observation-session observation-note
            make-segment segment?
            segment-hour segment-observations segment-closed?
            rsi-record-observation
            rsi-recorded
            rsi-segment-discard
            rsi-growth-ratio
            rsi-gates))

;;; "A signature is a triple of stage, category and subject — a stage such as
;;; `tool-call`, a category such as `timeout`, a subject such as `tool:terminal`."
(define-record-type <signature>
  (make-signature stage category subject)
  signature?
  (stage signature-stage)
  (category signature-category)
  (subject signature-subject))

;;; "An observation carries an idempotency key, a timestamp, a failure
;;; signature, and optionally a duration, a session reference and a single-line
;;; note."
(define-record-type <observation>
  (make-observation key timestamp signature duration session note)
  observation?
  (key observation-key)
  (timestamp observation-timestamp)
  (signature observation-signature)
  (duration observation-duration)
  (session observation-session)
  (note observation-note))

;;; "Observations are written per hour, each segment capped by a count; a full
;;; segment closes and a new one opens."
;;;
;;; A segment is where observations wait until one of them matters. The ledger
;;; holds conclusions, so raw observations live here and nowhere permanent.
(define-record-type <segment>
  (%make-segment hour observations closed?)
  segment?
  (hour segment-hour)
  (observations segment-observations set-segment-observations!)
  (closed? segment-closed?))

(define (make-segment hour)
  (%make-segment hour '() #f))

;;; "Re-sending the same record does not double-count: the key is the record's
;;; identity, not a hint."
;;;
;;; Returns #t when the observation was new, #f when that key already stands in
;;; the segment. Re-recording changes nothing: the first record stands.
(define (rsi-record-observation segment observation)
  (let ((key (observation-key observation)))
    (if (find (lambda (held) (equal? (observation-key held) key))
              (segment-observations segment))
        #f
        (begin
          (set-segment-observations!
           segment (cons observation (segment-observations segment)))
          #t))))

;;; Every observation the segment holds, oldest first.
(define (rsi-recorded segment)
  (reverse (segment-observations segment)))

;;; "A segment is a buffer, not the ledger." A segment may be compacted,
;;; archived or discarded; the ledger may not. This drops what the segment
;;; buffers and leaves the ledger — which holds conclusions — untouched.
(define (rsi-segment-discard segment)
  (%make-segment (segment-hour segment) '() #t))

;;; "The second gate is the core of the design. A signature never seen before
;;; has a baseline of zero, so its growth ratio is infinite: a new problem
;;; outranks an old one. A failure that always happens is not a regression,
;;; however often it happens."
(define (rsi-growth-ratio occurrences baseline)
  (cond ((zero? baseline) (if (zero? occurrences) 0 +inf.0))
        (else (/ occurrences baseline))))

;;; "A signature produces a request only when three conditions hold together."
;;; A refusal means: sporadic (count), chronic rather than new (growth), or
;;; already being handled (cooldown).
;;;
;;; "The gates are configuration. The floors and the cooldown are values of
;;; `config`; a deployment that wants a request sooner lowers a floor rather
;;; than replacing this component." CONFIG carries `count-floor`, `growth-floor`
;;; and the cooldown as values, and there is no flag that turns a gate off.
(define (rsi-gates config occurrences baseline cooldown-elapsed?)
  (and (>= occurrences (assq-ref config 'count-floor))
       (>= (rsi-growth-ratio occurrences baseline)
           (assq-ref config 'growth-floor))
       (if cooldown-elapsed? #t #f)))
