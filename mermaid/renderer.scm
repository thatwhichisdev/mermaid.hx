(require-builtin steel/process)
(require "providers.scm")
(provide render run-command available? renderer-identity output-limit)

(define output-limit 262144)
(define (available? name) (which name))

;; Nix store paths change on upgrades even when the PATH entry stays fixed.
(define (renderer-identity name)
  (define path (available? name))
  (and path (with-handler (lambda (_) path) (canonicalize-path path))))

;; Read bounded chunks. Closing a full pipe also releases a blocked writer.
(define (drain port)
  (define result
    (with-handler (lambda (_) 'renderer)
      (let loop ([parts '()] [size 0])
        (define part (read-bytes 8192 port))
        (cond [(eof-object? part)
               (if (null? parts) "" (bytes->string/utf8 (apply bytes-append (reverse parts))))]
              [(> (+ size (bytes-length part)) output-limit) 'oversize]
              [else (loop (cons part parts) (+ size (bytes-length part)))]))))
  (close-input-port port)
  result)

;; Steel kill consumes the handle, preventing a later wait. GNU timeout
;; supervises the child and supplies a waitable exit status even on expiry.
(define (run-command executable arguments source)
  (cond [(not (available? executable)) '(missing "" "")]
        [(not (available? "timeout")) '(missing-timeout "" "")]
        [else
         (define cmd (command "timeout" (append (list "-k" "1s" "--" "3s" executable) arguments)))
         (define child (Ok->value (spawn-process
                       (with-stdin-piped (with-stdout-piped (with-stderr-piped cmd))))))
         (define input (child-stdin child))
         (define output (child-stdout child))
         (define errors (child-stderr child))
         (define reader (spawn-native-thread (lambda () (drain errors))))
         (with-handler (lambda (_) #f) (display source input))
         (close-output-port input)
         (define stdout (drain output))
         (define stderr (thread-join! reader))
         (define status (Ok->value (wait child)))
         (list status stdout stderr)]))

(define (unsafe? line)
  (define (control? c)
    (define n (char->integer c))
    (or (< n 32) (and (>= n 127) (< n 160)) (= n 8232) (= n 8233)))
  (not (null? (filter control? (string->list line)))))

(define (echo-text text)
  (map trim (split-many (trim text) "\n")))

(define (normalize-output key output)
  (define lines (split-many (string-replace output "\r\n" "\n") "\n"))
  (define text (if (ends-with? output "\n")
                   (string-join (reverse (cdr (reverse lines))) "\n") output))
  (cond [(equal? "" (trim text)) '(empty)]
        [(equal? (echo-text text) (echo-text (invocation-source key))) '(echo)]
        [(member "```mermaid" (map trim lines)) '(renderer)]
        [(not (null? (filter unsafe? lines))) '(unsafe)]
        [else (list 'ok text)]))

(define (render key [runner run-command])
  (with-handler (lambda (_) '(renderer))
    (cond [(not key) '(unconfigured)]
          [(> (utf8-length (invocation-source key)) 4096) '(oversize)]
          [else
           (check-result key (runner (invocation-executable key) (invocation-arguments key)
                                     (invocation-source key)))])))

(define (check-result key result)
  (define status (car result))
  (define output (cadr result))
  (define errors (caddr result))
  (cond [(symbol? status) (list status)]
        [(member status '(124 137)) '(timeout)]
        [(member status '(126 127)) '(missing)]
        [(or (eq? output 'oversize) (eq? errors 'oversize)) '(oversize)]
        [(or (symbol? output) (symbol? errors)) '(renderer)]
        [(> (max (utf8-length output) (utf8-length errors)) output-limit) '(oversize)]
        [(equal? status 2) '(usage)]
        [(not (equal? status 0)) '(renderer)]
        [else (normalize-output key output)]))
