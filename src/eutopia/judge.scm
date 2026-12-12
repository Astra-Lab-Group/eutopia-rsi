;;; judge.scm — the process that decides whether a change really is a change.
;;;
;;; The contract is `docs/reference/judge.md`. This module starts the judge and
;;; states the rule it applies when no measurement exists. How the judge scores
;;; is the judge's implementation, and the four objectives are computed by a
;;; run outside this contract.

(define-module (eutopia judge)
  #:use-module (ice-9 iconv)
  #:use-module (rnrs bytevectors)
  #:export (judge-start
            judge-rule-on-evidence
            judge-rule-on-measurement
            validation-digest
            judge-score))

;;; Close every descriptor this process inherited, keeping only its own
;;; standard streams. "Own namespace | It does not appear in the harness's
;;; process list and shares no file descriptors."
;;;
;;; `/proc/self/fd` is the honest enumeration, and without it there is none: a
;;; descriptor that cannot be counted is a descriptor that survives, so the
;;; judge refuses to start rather than run having kept the harness's.
(define (close-inherited-descriptors!)
  (let ((dir (catch #t (lambda () (opendir "/proc/self/fd")) (lambda _ #f))))
    (unless dir
      (exit 126))
    ;; The enumeration is collected before anything is closed: the directory
    ;; stream has a descriptor of its own, and closing it mid-read ends the
    ;; read.
    (let loop ((fds '()))
      (let ((entry (readdir dir)))
        (if (eof-object? entry)
            (begin
              (closedir dir)
              (for-each (lambda (fd)
                          (catch #t
                            (lambda () (close-fdes fd))
                            (lambda _ #t)))
                        fds))
            (let ((fd (string->number entry)))
              (loop (if (and fd (> fd 2)) (cons fd fds) fds))))))))

;;; "The judge is a separate process with four properties": own source, own
;;; credentials, own namespace, one-way channel.
;;;
;;; PROGRAM is the judge the deployer installed — its source is not on a path
;;; this harness loads. The child replaces its image with that program and
;;; inherits no descriptor of ours; the parent receives a process id and keeps
;;; the observation channel, which carries requests one way.
(define (judge-start program . arguments)
  ;; What the harness has buffered must leave it before the fork: a fork copies the buffer,
  ;; and the copy would leave with the judge — the harness's output arriving twice.
  (force-output)
  (let ((pid (primitive-fork)))
    (if (zero? pid)
        (begin
          (close-inherited-descriptors!)
          ;; Own credentials: the judge inherits no variable of ours. An empty environment
          ;; is the only one that cannot carry a credential across, and the program is
          ;; named by an absolute path, so nothing here needs PATH.
          (apply execle program '() program arguments)
          ;; execle returns only when it failed. A judge that cannot be started answers
          ;; nothing, and silence is not consent.
          (exit 127))
        pid)))

;;; "Where none exists, the verdict is about the evidence." The judge checks
;;; that the change is well formed and that a review stands behind it. It does
;;; not ask whether the change made anything better, because nothing was
;;; measured and nothing outside the change can say so.
;;;
;;; EVIDENCE is an association list carrying `well-formed?` and `review`. The
;;; answer is `adopted`, or `rejected` with every breach listed.
(define (judge-rule-on-evidence evidence)
  (let* ((well-formed? (and (assq-ref evidence 'well-formed?) #t))
         (review (assq-ref evidence 'review))
         (breaches (append (if well-formed? '() '(not-well-formed))
                           (if review '() '(no-review-stands-behind-it)))))
    (if (null? breaches)
        'adopted
        (cons 'rejected breaches))))

;;; A relative move of one objective against itself, which is what the token and
;;; latency maxima are stated in.
(define (relative-change before after)
  (cond ((zero? before) (if (zero? after) 0 +inf.0))
        (else (/ (- after before) before))))

;;; "Where a measurement exists, the verdict is about the change. The four
;;; objectives are compared before and after, and a breach is a reason to
;;; reject."
;;;
;;; "The limits those objectives are compared against are configuration. A
;;; breach names the objective and how far it went." LIMITS carries
;;; `pass-delta-min`, `tokens-delta-max`, `latency-delta-max` and
;;; `violations-delta-max`; BEFORE and AFTER carry the four objectives.
;;;
;;; The answer is `adopted`, or `rejected` with every breach listed — the
;;; objectives are judged together, so the list is not cut short at the first.
(define (judge-rule-on-measurement limits before after)
  (let* ((pass-delta (- (assq-ref after 'pass) (assq-ref before 'pass)))
         (tokens-delta (relative-change (assq-ref before 'tokens)
                                        (assq-ref after 'tokens)))
         (latency-delta (relative-change (assq-ref before 'latency-ms)
                                         (assq-ref after 'latency-ms)))
         (violations-delta (- (assq-ref after 'violations)
                              (assq-ref before 'violations)))
         (breaches
          (append
           (if (< pass-delta (assq-ref limits 'pass-delta-min))
               (list (list 'pass pass-delta)) '())
           (if (> tokens-delta (assq-ref limits 'tokens-delta-max))
               (list (list 'tokens tokens-delta)) '())
           (if (> latency-delta (assq-ref limits 'latency-delta-max))
               (list (list 'latency-ms latency-delta)) '())
           (if (> violations-delta (assq-ref limits 'violations-delta-max))
               (list (list 'violations violations-delta)) '()))))
    (if (null? breaches)
        'adopted
        (cons 'rejected breaches))))

;;; FNV-1a over the text's UTF-8 bytes: stable across runs and machines, and
;;; reproducible from another language, which a seeded `hash` is not.
(define (fnv1a text)
  (let ((bytes (string->bytevector text "UTF-8")))
    (let loop ((index 0) (hash 2166136261))
      (if (= index (bytevector-length bytes))
          hash
          (loop (+ index 1)
                (modulo (* (logxor hash (bytevector-u8-ref bytes index))
                           16777619)
                        4294967296))))))

;;; "The request carries the validation set together with its digest." The digest
;;; is of the set's own content: `write` is the canonical form, so two sets with
;;; the same content digest alike and an edit does not.
(define (validation-digest validation-set)
  (let ((text (call-with-output-string
               (lambda (port) (write validation-set port)))))
    (number->string (fnv1a text) 16)))

;;; "The judge checks the digest against the set it holds, and a mismatch is
;;; refused rather than scored." A refusal is its own answer: it is neither an
;;; adoption nor a rejection, because nothing was measured against what the
;;; judge holds.
(define (judge-score held-validation-set digest limits before after)
  (if (string=? (validation-digest held-validation-set) digest)
      (judge-rule-on-measurement limits before after)
      'refused))
