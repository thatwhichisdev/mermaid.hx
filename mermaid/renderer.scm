(require-builtin steel/process)
(provide render run-mercat available? renderer-identity output-limit)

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
(define (run-mercat executable arguments source)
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

(define (header? source)
  (let loop ([lines (split-many source "\n")])
    (and (pair? lines)
         (let ([line (trim (car lines))])
           (if (or (equal? line "") (starts-with? line "%%"))
               (loop (cdr lines))
               (let ([words (filter (lambda (s) (not (equal? s "")))
                                    (split-many (string-replace line "\t" " ") " "))])
                 (or (member (car words) '("sequenceDiagram" "classDiagram" "stateDiagram"
                                            "stateDiagram-v2" "erDiagram"))
                     (and (member (car words) '("graph" "flowchart"))
                          (pair? (cdr words))
                          (member (car (split-many (cadr words) ";"))
                                  '("LR" "RL" "TD" "TB" "BT"))))))))))

(define (unsafe? line)
  (define (control? c)
    (define n (char->integer c))
    (or (< n 32) (and (>= n 127) (< n 160)) (= n 8232) (= n 8233)))
  (not (null? (filter control? (string->list line)))))

(define (normalize-output source output)
  (define lines (split-many (string-replace output "\r\n" "\n") "\n"))
  (define text (if (ends-with? output "\n")
                   (string-join (reverse (cdr (reverse lines))) "\n") output))
  (cond [(equal? "" (trim text)) '(empty)]
        [(starts-with? (trim text) "<PARSE ERROR:") '(renderer)]
        [(or (equal? (trim text) (trim source)) (header? text)) '(echo)]
        [(not (null? (filter unsafe? lines))) '(unsafe)]
        [else (list 'ok text)]))

(define (render key [runner run-mercat])
  (define source (car key))
  (define args (list "--format" "plain" "--width" (number->string (cadr key))
                     "--layout" (symbol->string (caddr key))))
  (with-handler (lambda (_) '(renderer))
    (cond [(> (utf8-length source) 4096) '(oversize)]
          [(not (header? source)) '(unsupported)]
          [else
           ;; Mercat treats an indented header as ordinary Markdown.
           (define result (runner (list-ref key 3) args (trim-start source)))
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
                 [else (normalize-output source output)])])))
