(provide defaults configure effective-width candidate normalize block-start block-end
         block-anchor block-source contains? render-key lookup remember unique-keys
         ticket current? due? bounded work-list cache-result merge-hints moved-anchors
         resize-needed? blocks-at)

(define defaults
  (hash 'executable "mercat" 'layout 'auto 'mode 'inline 'auto-render #f
        'debounce-ms 400 'max-width 120))

(define (configure base options)
  (define result base)
  (for-each
   (lambda (key)
     (define value (hash-get options key))
     (unless
       (case key
         [(executable) (and (string? value) (not (equal? "" (trim value))))]
         [(layout) (member value '(auto sugiyama tree force))]
         [(mode) (member value '(popup inline))]
         [(auto-render) (boolean? value)]
         [(debounce-ms) (and (integer? value) (>= value 0))]
         [(max-width) (and (integer? value) (<= 20 value) (<= value 1000))]
         [else #f])
       (error "Invalid Mermaid option" key))
     (set! result (hash-insert result key value)))
   (hash-keys->list options))
  result)

(define (effective-width columns cap)
  (and (>= columns 20) (min columns cap)))

;; Character positions in the original snapshot. Prefixes are the ranges of
;; Markdown block_continuation children, including the one before the closer.
(struct candidate (open close end language prefixes) #:transparent)
(struct block (start end anchor source) #:transparent)

(define (line-start text pos)
  (let loop ([i pos])
    (if (or (= i 0) (equal? (string-ref text (- i 1)) #\newline))
        i (loop (- i 1)))))

(define (without-ending text end)
  (let loop ([i end])
    (if (and (> i 0) (member (string-ref text (- i 1)) '(#\return #\newline)))
        (loop (- i 1)) i)))

(define (unindent line count)
  (let loop ([i 0])
    (if (and (< i count) (< i (string-length line)) (equal? #\space (string-ref line i)))
        (loop (+ i 1))
        (substring line i (string-length line)))))

(define (run-length line marker start)
  (let loop ([i start])
    (if (and (< i (string-length line)) (equal? marker (string-ref line i)))
        (loop (+ i 1)) (- i start))))

(define (matching? header indent tail)
  (define marker (string-ref header indent))
  (define size (run-length header marker indent))
  (and (member marker '(#\~ #\`)) (>= size 3)
       (>= (string-length tail) size)
       (= (run-length tail marker 0) (string-length tail))))

;; Only consume a continuation on its own line. A blank line in a list
;; can have no prefix at all. Advance in original characters, including CR.
(define (payload lines position prefixes indent)
  (let loop ([rest lines] [pos position] [ranges prefixes] [acc '()])
    (cond [(or (null? rest) (null? (cdr rest))) (string-join (reverse acc) "\n")]
          [else
           (define line (car rest))
           (define skip? (and (pair? ranges) (= pos (caar ranges))))
           (define start (if skip? (- (cdar ranges) pos) 0))
           (define end (without-ending line (string-length line)))
           (define content (substring line (min start end) end))
           (loop (cdr rest) (+ pos (string-length line) 1)
                 (if skip? (cdr ranges) ranges)
                 (cons (unindent content indent) acc))])))

(define (normalize text capture)
  (define open (candidate-open capture))
  (define close (candidate-close capture))
  (define end (candidate-end capture))
  (and close (equal? "mermaid" (string-downcase (candidate-language capture)))
       (let* ([anchor (without-ending text end)]
              [raw (substring text open (line-start text close))]
              [lines (split-many raw "\n")]
              [header (car lines)]
              [indent (run-length header #\space 0)]
              [tail (trim (substring text close anchor))])
         (and (< indent (string-length header))
              (matching? header indent tail)
              (let ([body (payload (cdr lines) (+ open (string-length header) 1)
                                   (candidate-prefixes capture) indent)])
                (and (not (equal? "" (trim body)))
                     (block (line-start text open) end anchor body)))))))

(define (contains? b pos)
  (and (<= (block-start b) pos) (< pos (block-end b))))

(define (resize-needed? rendered-width width)
  (and width (not (equal? rendered-width width))))

;; Preserve document order and distinguish identical diagrams at different fences.
(define (blocks-at blocks anchors)
  (filter (lambda (b) (member (block-anchor b) anchors)) blocks))

;; Steelix appends annotations. Rebuild in document order even when users
;; request the last diagram first. A new result replaces the same anchor.
(define (merge-hints previous additions)
  (define kept (filter (lambda (entry) (not (assoc (car entry) additions))) previous))
  (sort (append kept additions) (lambda (a b) (< (car a) (car b)))))

(define (common-length left right)
  (let loop ([a left] [b right] [count 0])
    (if (and (pair? a) (pair? b) (equal? (car a) (car b)))
        (loop (cdr a) (cdr b) (+ count 1))
        count)))

;; The change hook gives us the old rope, without the transaction. Treat
;; the differing span as one replacement and follow Helix's Assoc::After.
(define (moved-anchors old new anchors)
  (define before (string->list old))
  (define after (string->list new))
  (define start (common-length before after))
  (define suffix (min (- (length before) start) (- (length after) start)
                      (common-length (reverse before) (reverse after))))
  (define end (- (length before) suffix))
  (define delta (- (length after) (length before)))
  (map (lambda (pos)
         (if (< pos start) pos (+ (max pos end) delta)))
       anchors))

(define (render-key source width options [identity #f])
  (list source width (hash-get options 'layout) (hash-get options 'executable) identity))

(define (bounded items limit)
  (if (> (length items) limit) (take items limit) items))

(define (lookup entries key)
  (define pair (assoc key entries))
  (and pair (cdr pair)))

(define (remember entries key value limit)
  (bounded (cons (cons key value)
                 (filter (lambda (entry) (not (equal? key (car entry)))) entries))
           limit))

(define (unique-keys keys)
  (let loop ([rest keys] [acc '()])
    (cond [(null? rest) (reverse acc)]
          [(member (car rest) acc) (loop (cdr rest) acc)]
          [else (loop (cdr rest) (cons (car rest) acc))])))

(define (work-list keys cache force?)
  (filter (lambda (key) (or force? (not (lookup cache key)))) (unique-keys keys)))

(define (cache-result cache key result)
  (if (eq? (car result) 'ok) (remember cache key result 32)
      (filter (lambda (entry) (not (equal? key (car entry)))) cache)))

(struct ticket (owner generation width options intent) #:transparent)
(define (current? request active)
  (and active (equal? request active)))
(define (due? started now delay)
  (>= (- now started) delay))
