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
            make-trigger trigger?
            trigger-signature trigger-count trigger-request-id
            make-change change?
            change-component change-version change-summary
            make-evidence evidence?
            evidence-validation-set evidence-digest evidence-before
            evidence-after
            make-ledger-entry ledger-entry?
            ledger-entry-id ledger-entry-at ledger-entry-trigger
            ledger-entry-change ledger-entry-evidence ledger-entry-verdict
            ledger-entry-breaches
            make-ledger ledger?
            rsi-ledger-append
            rsi-ledger-at
            make-request request?
            request-id request-agent request-at request-signature
            request-count request-baseline request-first-at request-last-at
            request-samples
            make-cooldown
            rsi-cooldown-elapsed?
            rsi-request-for
            rsi-growth-ratio
            rsi-gates
            ;; the component protocol, from docs/reference/assembly.md
            component-provides component-version rsi-service rsi-effect-body))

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

;;; "The trigger is the signature, how often it appeared, and the request it
;;; came from, so a reader can tell which failure the entry answers."
(define-record-type <trigger>
  (make-trigger signature count request-id)
  trigger?
  (signature trigger-signature)
  (count trigger-count)
  (request-id trigger-request-id))

;;; "The change names the component and the version it reached — a commit and a
;;; channel pin — and what was altered. The ledger records where the change
;;; lives; the commit is the diff."
(define-record-type <change>
  (make-change component version summary)
  change?
  (component change-component)
  (version change-version)
  (summary change-summary))

;;; "The evidence is the validation set together with the digest it was pinned
;;; with, and the four objectives before and after. Where no run exists, it is
;;; the form of the change and the review standing behind it instead."
(define-record-type <evidence>
  (make-evidence validation-set digest before after)
  evidence?
  (validation-set evidence-validation-set)
  (digest evidence-digest)
  (before evidence-before)
  (after evidence-after))

;;; "An entry records three things: the pattern that triggered it, the change it
;;; produced, and how that change was judged." The verdict is `adopted` or
;;; `rejected`, and a rejection lists every breach.
(define-record-type <ledger-entry>
  (make-ledger-entry id at trigger change evidence verdict breaches)
  ledger-entry?
  (id ledger-entry-id)
  (at ledger-entry-at)
  (trigger ledger-entry-trigger)
  (change ledger-entry-change)
  (evidence ledger-entry-evidence)
  (verdict ledger-entry-verdict)
  (breaches ledger-entry-breaches))

;;; "An entry is never edited." The ledger is append-only: an entry joins it
;;; once and is read thereafter. A component measured at a later version is a
;;; later entry, never a rewrite of this one.
(define-record-type <ledger>
  (%make-ledger entries)
  ledger?
  (entries ledger-entries set-ledger-entries!))

(define (make-ledger)
  (%make-ledger '()))

(define (rsi-ledger-append ledger entry)
  (set-ledger-entries! ledger (cons entry (ledger-entries ledger))))

;;; "How good was this component at that version" — answered by what the ledger
;;; already holds.
(define (rsi-ledger-at ledger component version)
  (filter (lambda (entry)
            (let ((change (ledger-entry-change entry)))
              (and (string=? (change-component change) component)
                   (string=? (change-version change) version))))
          (ledger-entries ledger)))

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

;;; "A request names the signature it came from and the statistics that crossed
;;; the gates ... and an id that is the request's identity — the same request
;;; sent twice opens one case, not two."
(define-record-type <request>
  (%make-request id agent at signature count baseline first-at last-at samples)
  request?
  (id request-id)
  (agent request-agent)
  (at request-at)
  (signature request-signature)
  (count request-count)
  (baseline request-baseline)
  (first-at request-first-at)
  (last-at request-last-at)
  (samples request-samples))

;;; The cooldown is per signature: it holds the last time a request was produced
;;; for one.
(define (make-cooldown)
  (make-hash-table))

;;; "The cooldown since the last request for this signature has elapsed."
(define (rsi-cooldown-elapsed? cooldown signature at seconds)
  (let ((last (hash-ref cooldown signature)))
    (or (not last) (>= (- at last) seconds))))

;;; The same signature observed at the same instant is the same case, so the id
;;; is derived from those rather than from a counter.
(define (request-id-for agent signature at)
  (string-append agent ":"
                 (signature-stage signature) "/"
                 (signature-category signature) "/"
                 (signature-subject signature) "@"
                 (number->string at)))

;;; "A signature produces a request only when three conditions hold together."
;;; A cooldown that has not elapsed produces nothing: the case is already open.
(define (rsi-request-for config cooldown signature statistics agent at)
  (let ((count (assq-ref statistics 'count))
        (baseline (assq-ref statistics 'baseline))
        (seconds (assq-ref config 'cooldown-seconds)))
    (if (rsi-gates config count baseline
                   (rsi-cooldown-elapsed? cooldown signature at seconds))
        (begin
          (hash-set! cooldown signature at)
          (%make-request (request-id-for agent signature at)
                         agent at signature count baseline
                         (assq-ref statistics 'first-at)
                         (assq-ref statistics 'last-at)
                         (assq-ref statistics 'samples)))
        #f)))

;;; ---------------------------------------------------------------------------
;;; The component
;;; ---------------------------------------------------------------------------
;;;
;;; assembly.md: "every module that provides components exports what it provides". This
;;; component publishes the operations the loop calls; it decides nothing about whether a
;;; change is one — that is the judge's work, and the judge is a separate process.

(define (component-provides) '(eutopia-rsi))
(define (component-version) "0.2.0")

(define (rsi-service)
  "What a consumer of this component may call. The operations are the ones the loop and the
ledger need; nothing here opens a file or starts a process."
  (list 'service
        (cons 'record rsi-record-observation)
        (cons 'recorded rsi-recorded)
        (cons 'request-for rsi-request-for)
        (cons 'gates rsi-gates)
        (cons 'cooldown-elapsed? rsi-cooldown-elapsed?)
        (cons 'ledger-append rsi-ledger-append)
        (cons 'ledger-at rsi-ledger-at)))

;; The context is reached by name, not by import: this module is loaded into a harness that
;; already carries cordis, and a compile-time import would make every repository that tests
;; rsi carry the harness too.
(define (provide-into-context! ctx key value)
  (let ((module (resolve-module '(eutopia cordis) #:ensure #f)))
    (unless module
      (error "rsi: no (eutopia cordis) to provide into"))
    ((module-ref module 'ctx-provide) ctx key value)))

(define (rsi-effect-body ctx config)
  "The component's effect body. The improvement machinery holds no configuration of its own:
  the thresholds are the deployment's, and they arrive per call."
  (provide-into-context! ctx 'eutopia-rsi (rsi-service))
  (list 'provided 'eutopia-rsi))
