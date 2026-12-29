(require "mermaid/mermaid/model.scm")
(provide check check-error check-count graph sample fake-runner)

(define count 0)
(define (check-count) count)
(define (check actual expected label)
  (unless (equal? actual expected)
    (error label "expected" expected "got" actual))
  (set! count (+ count 1)))

(define (check-error message action)
  (define result
    (with-handler (lambda (err) (error-object-message err))
      (begin (action) #f)))
  (check (and result (string-contains? result message)) #t
         (string-append "Expected error " message ", got " (to-string result))))

(define graph "graph LR\n A --> B")
(define (sample prefix ending)
  (define start (string-length prefix))
  (define header "~~~mermaid\n")
  (define body (string-append header graph "\n"))
  (define source (string-append prefix body "~~~" ending))
  (normalize source (candidate start (+ start (string-length body))
                               (string-length source) "mermaid" '())))

(define (fake-runner response)
  (lambda (name args input) response))
