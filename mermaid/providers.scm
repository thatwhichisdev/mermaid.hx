(provide provider? provider-executable render-key invocation-source
         invocation-executable invocation-arguments)

;; A provider is a literal argv template. Only the symbol width expands.
(define (provider? value)
  (and (list? value) (pair? value) (string? (car value))
       (not (equal? (trim (car value)) ""))
       (null? (filter (lambda (arg) (not (or (string? arg) (eq? arg 'width))))
                      (cdr value)))))

(define (provider-executable options)
  (define command (hash-get options 'provider))
  (and command (car command)))

;; The cache key describes exactly what the worker will run.
(struct invocation (source width executable arguments identity) #:transparent)

(define (render-key source width options [identity #f])
  (define command (hash-get options 'provider))
  (and command
       (invocation
        (if (hash-get options 'trim-start) (trim-start source) source)
        width (car command)
        (map (lambda (arg) (if (eq? arg 'width) (number->string width) arg)) (cdr command))
        identity)))
