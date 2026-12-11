;;; rsi.scm — what an instance records, and what it decides to change.
;;;
;;; The contract is `docs/reference/rsi.md`. Every procedure restates a sentence
;;; of it; none of them decides whether a change is one, because that is the
;;; judge's work and the judge is a separate process.

(define-module (eutopia rsi)
  #:use-module (srfi srfi-9)
  #:use-module (ice-9 hash-table)
  #:export (make-signature signature?
            signature-stage signature-category signature-subject
            make-observation observation?
            observation-key observation-timestamp observation-signature
            observation-duration observation-session observation-note
            make-ledger ledger?
            rsi-record-observation
            rsi-recorded
            make-segment segment?
            segment-hour segment-observations segment-closed?
            rsi-segment-discard))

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

;;; The ledger is the source of truth: an append-ordered record of observations
;;; keyed by their idempotency key.
(define-record-type <ledger>
  (%make-ledger table order)
  ledger?
  (table ledger-table)
  (order ledger-order set-ledger-order!))

(define (make-ledger)
  (%make-ledger (make-hash-table) '()))

;;; "Re-sending the same record does not double-count: the key is the record's
;;; identity, not a hint."
;;;
;;; Returns #t when the observation was new, #f when that key was already
;;; recorded. Re-recording changes nothing: the first record stands.
(define (rsi-record-observation ledger observation)
  (let* ((table (ledger-table ledger))
         (key (observation-key observation)))
    (if (hash-ref table key)
        #f
        (begin
          (hash-set! table key observation)
          (set-ledger-order! ledger (cons key (ledger-order ledger)))
          #t))))

;;; Every observation the ledger holds, oldest first.
(define (rsi-recorded ledger)
  (map (lambda (key) (hash-ref (ledger-table ledger) key))
       (reverse (ledger-order ledger))))

;;; "Observations are written per hour, each segment capped by a count; a full
;;; segment closes and a new one opens."
(define-record-type <segment>
  (make-segment hour observations closed?)
  segment?
  (hour segment-hour)
  (observations segment-observations)
  (closed? segment-closed?))

;;; "A segment is a buffer, not the ledger." A segment may be compacted,
;;; archived or discarded; the ledger may not. This drops what the segment
;;; buffers and leaves the ledger — the source of truth — untouched.
(define (rsi-segment-discard segment)
  (make-segment (segment-hour segment) '() #t))
