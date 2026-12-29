(require (prefix-in ui. "helix/components.scm"))
(require "helix/editor.scm")
(require "helix/misc.scm")
(require "helix/treesitter.scm")
(require-builtin helix/core/text as text.)
(require-builtin steel/time)
(require "mermaid/model.scm")
(require "mermaid/renderer.scm")

(provide mermaid-toggle mermaid-render mermaid-render-all mermaid-clear
         mermaid-refresh mermaid-preview mermaid-configure!)

(define options defaults)
(define preferences '())
(define cache '())
(define generation 0)
(define active #f)
(define columns #f)
(define changed #f)
(define request #f)
(define snapshot #f)
(define waiting? #f)
(define visible? #f)
(define job #f)
(define running #f)
(define pending '())
(define placements '())
(define results '())
(define painted '())
(define anchors '())

(define (owner)
  (define view (editor-focus))
  (define doc (editor->doc-id view))
  (and (equal? "markdown" (editor-document->language doc))
       (cons (doc-id->usize doc) view)))

(define (inline? intent)
  (and (not (eq? intent 'preview)) (eq? (hash-get options 'mode) 'inline)))

(define (width)
  (define rect (editor-focused-buffer-area))
  ;; Steelix exposes the split rectangle including the default seven-column gutter.
  (define gutter (if (inline? 'all) 7 0))
  (and rect (effective-width (- (ui.area-width rect) gutter)
                             (hash-get options 'max-width) (hash-get options 'min-width))))

(define (automatic?)
  (and active (provider-executable options)
       (case (lookup preferences active)
         [(on) #t] [(off) #f]
         [else (hash-get options 'auto-render)])))

(define (notice message) (set-status! (string-append "Mermaid: " message)))

;; Traverse only the outer Markdown tree. Stop at every fenced block, even
;; when its info string names a different language.
(define (blocks doc source rope)
  (define tree (document->tree doc))
  (define found '())
  (define (start node) (text.rope-byte->char rope (tsnode-start-byte node)))
  (define (end node) (text.rope-byte->char rope (tsnode-end-byte node)))
  (define (kind name)
    (lambda (node) (equal? (tsnode-kind node) name)))
  (define (capture node children)
    (define marks (filter (kind "fenced_code_block_delimiter") children))
    (define info (filter (kind "info_string") children))
    (define body (filter (kind "code_fence_content") children))
    (when (and (= 2 (length marks)) (pair? info) (pair? body)
               (not (tsnode-missing? (cadr marks))))
      (define languages (filter (kind "language") (tsnode-named-children (car info))))
      (when (pair? languages)
        (define language (car languages))
        (define prefixes
          (filter (kind "block_continuation")
                  (append children (tsnode-named-children (car body)))))
        (define b
          (normalize source
            (candidate (start (car marks)) (start (cadr marks)) (end node)
                       (substring source (start language) (end language))
                       (map (lambda (p) (cons (start p) (end p))) prefixes))))
        (when b (set! found (cons b found))))))
  (define (walk node)
    (define children (tsnode-named-children node))
    (if (equal? "fenced_code_block" (tsnode-kind node))
        (capture node children)
        (for-each walk children)))
  (when tree (walk (tstree->root tree)))
  (reverse found))

(define (show! content)
  (define rows (list->vector (split-many content "\n")))
  (define top 0)
  (define left 0)
  (define longest (apply max (map string-length (vector->list rows))))
  (define (draw state area frame)
    (define height (ui.area-height area))
    (define width (ui.area-width area))
    (define style (ui.theme-scope-ref "ui.text"))
    (ui.buffer/clear frame area)
    (let loop ([i 0])
      (when (and (< i height) (< (+ i top) (vector-length rows)))
        (define row (vector-ref rows (+ i top)))
        (when (< left (string-length row))
          (ui.frame-set-string! frame (ui.area-x area) (+ (ui.area-y area) i)
            (substring row left (min (string-length row) (+ left width))) style))
        (loop (+ i 1)))))
  (define (handle state event)
    (cond [(not (ui.key-event? event)) ui.event-result/consume]
          [(or (ui.key-event-escape? event) (equal? #\q (ui.key-event-char event)))
           (set! visible? #f)
           ui.event-result/close]
          [else
           (case (ui.key-event-char event)
             [(#\j) (set! top (min (- (vector-length rows) 1) (+ top 1)))]
             [(#\k) (set! top (max 0 (- top 1)))]
             [(#\h) (set! left (max 0 (- left 1)))]
             [(#\l) (set! left (min (- longest 1) (+ left 1)))])
           ui.event-result/consume]))
  (set! visible? #t)
  (wake! #f)
  (push-component! (ui.new-component! "mermaid.hx" #f draw (hash "handle_event" handle))))

(define (invalidate!)
  (when visible?
    (set! visible? #f)
    (pop-last-component-by-name! "mermaid.hx"))
  (when waiting?
    (set! waiting? #f)
    (pop-last-component-by-name! "mermaid.hx/wait"))
  (set! snapshot #f)
  (set! generation (+ generation 1))
  (set! changed #f)
  (set! request #f)
  (set! pending '())
  (set! placements '())
  (set! anchors '())
  (set! results '()))

;; Keep requested anchors even if a resize interrupts the first render.
;; Only the focused view can be changed by Steelix.
(struct display-state (source width hints wanted options))

(define (remember-display! state)
  (set! painted (cons (cons active state)
                       (filter (lambda (entry) (not (equal? active (car entry)))) painted)))
  (wake! #f))

(define (clear-hints!)
  (define here (owner))
  (define state (lookup painted here))
  (when state
    (define current (text.rope->string (editor->text (editor->doc-id (editor-focus)))))
    (define positions (map car (display-state-hints state)))
    (define source (display-state-source state))
    (define targets (if (equal? source current) positions
                        (moved-anchors source current positions)))
    (for-each (lambda (pos) (remove-inlay-hint pos "")) targets)
    (set! painted (filter (lambda (entry) (not (equal? here (car entry)))) painted))))

(define (paint! intent pages)
  (define state (lookup painted active))
  (define keep (if (and (eq? intent 'one) state) (display-state-hints state) '()))
  (define additions
    (map (lambda (pos page) (cons pos (string-append "\n" page))) anchors pages))
  (define hints (merge-hints keep additions))
  (clear-hints!)
  (for-each (lambda (hint) (add-inlay-hint (car hint) (cdr hint))) hints)
  (remember-display! (display-state snapshot columns hints (map car hints) options)))

;; A command prompt or an edit started while rendering must retain focus.
;; Forward the first new key and retire the pending presentation.
(define (guard-input!)
  (define (handle state event)
    (cond [(or (ui.key-event? event) (ui.paste-event? event))
           (set! waiting? #f)
           (invalidate!)
           ui.event-result/ignore-and-close]
          [else ui.event-result/ignore]))
  (set! waiting? #t)
  (push-component!
    (ui.new-component! "mermaid.hx/wait" #f (lambda (state area frame) #f)
                       (hash "handle_event" handle))))

(define (rescan!)
  (invalidate!)
  (when (and (automatic?) columns) (set! changed (current-milliseconds))))

(define (observe!)
  (define next (owner))
  (define size (and next (width)))
  (unless (and (equal? active next) (equal? columns size))
    (set! active next)
    (set! columns size)
    (define state (lookup painted active))
    (when state
      (define doc (editor->doc-id (editor-focus)))
      (unless (and (equal? options (display-state-options state))
                   (equal? (display-state-source state) (text.rope->string (editor->text doc))))
        (clear-hints!)))
    (rescan!)))

(define (describe result)
  (if (eq? (car result) 'ok) (cadr result)
      (string-append "[Mermaid: " (symbol->string (car result)) "]")))

(define (finish!)
  (define doc (editor->doc-id (editor-focus)))
  (define valid? (equal? snapshot (text.rope->string (editor->text doc))))
  (define pages (map (lambda (key) (describe (lookup results key))) placements))
  (define intent (car request))
  (when (and valid? (inline? intent)) (paint! intent pages))
  (invalidate!)
  (when (and valid? (not (inline? intent)) (not (eq? intent 'auto)))
    (show! (string-join pages "\n\n"))))

(define (poll!)
  (if (thread-finished? job)
      (let ([key running] [result (with-handler (lambda (_) '(renderer)) (thread-join! job))])
        (set! job #f)
        (set! running #f)
        (observe!)
        (when (and request (pair? pending) (equal? key (car pending))
                   (current? (cdr request) (ticket active generation columns options (car request))))
          (set! cache (cache-result cache key result))
          (set! results (cons (cons key result) results))
          (set! pending (cdr pending)))
        (advance!))
      (enqueue-thread-local-callback-with-delay 25 poll!)))

(define (advance!)
  (when (and request (not job))
    (define intent (car request))
    (define token (cdr request))
    (cond [(not (current? token (ticket (owner) generation (width) options intent)))
           (invalidate!)]
          [(pair? pending)
           (define key (car pending))
           (set! running key)
           (set! job (spawn-native-thread (lambda () (render key))))
           (enqueue-thread-local-callback-with-delay 25 poll!)]
          [else (finish!)])))

(define (start! intent)
  (observe!)
  (invalidate!)
  (cond [(not active) (notice "Markdown buffers only")]
        [(not (provider-executable options)) (notice "Set 'provider in mermaid-configure!")]
        [(not columns) (notice "Split is narrower than min-width")]
        [else
         (define doc (editor->doc-id (editor-focus)))
         (define rope (editor->text doc))
         (define source (text.rope->string rope))
         (define all (blocks doc source rope))
         (define state (lookup painted active))
         (define wanted
           (if (and state (equal? source (display-state-source state)))
               (display-state-wanted state) '()))
         (define selected
           (case intent
             [(resize) (blocks-at all wanted)]
             [(one preview)
              (define under-cursor (filter (lambda (b) (contains? b (cursor-position))) all))
              (if (and (inline? intent) (pair? under-cursor) state
                       (resize-needed? (display-state-width state) columns))
                  (blocks-at all (cons (block-anchor (car under-cursor)) wanted))
                  under-cursor)]
             [else all]))
         (cond [(null? selected)
                (when (member intent '(all force auto resize)) (clear-hints!))
                (unless (member intent '(auto resize)) (notice "No complete Mermaid block here"))]
               [else
                (define targets (if (member intent '(one resize)) selected (bounded selected 64)))
                (when (and (> (length selected) 64) (member intent '(all force)))
                  (notice "Showing first 64 blocks"))
                (define identity (renderer-identity (provider-executable options)))
                (set! anchors (map block-anchor targets))
                (when (inline? intent)
                  (define requested (if (eq? intent 'one) (unique-keys (append wanted anchors)) anchors))
                  (remember-display!
                    (display-state source #f (if state (display-state-hints state) '()) requested options)))
                (set! placements
                  (map (lambda (b) (render-key (block-source b) columns options identity))
                       targets))
                (set! request (cons intent (ticket active generation columns options intent)))
                (set! snapshot source)
                (set! results (if (eq? intent 'force) '() cache))
                (set! pending (work-list placements cache (eq? intent 'force)))
                (when (and (not (inline? intent)) (not (eq? intent 'auto)) (or job (pair? pending)))
                  (guard-input!))
                (advance!)])]))

(define (mermaid-clear)
  (observe!)
  (invalidate!)
  (clear-hints!)
  (when active (set! preferences (remember preferences active 'off 64)))
  (notice "Cleared"))

(define (mermaid-toggle)
  (observe!)
  (cond [(not (provider-executable options)) (notice "Set 'provider in mermaid-configure!")]
        [active
         (define enable (not (automatic?)))
         (unless enable (clear-hints!))
         (set! preferences (remember preferences active (if enable 'on 'off) 64))
         (rescan!)
         (wake! #f)
         (notice (if enable "Background rendering on" "Background rendering off"))]))

(define (mermaid-render) (start! 'one))
(define (mermaid-preview) (start! 'preview))
(define (mermaid-render-all) (start! 'all))
(define (mermaid-refresh) (start! 'force))

(define (mermaid-configure! overrides)
  (define next (configure options overrides))
  (unless (equal? next options)
    (when active (clear-hints!))
    (unless (equal? (hash-get options 'auto-render) (hash-get next 'auto-render))
      (set! preferences '()))
    (set! options next)
    (set! cache '())
    (rescan!)
    (wake! #f)))

(register-hook 'document-changed
  (lambda (doc old)
    (when (and (pair? painted) (= (doc-id->usize doc) (doc-id->usize (editor->doc-id (editor-focus)))))
      (clear-hints!))
    (when (and active (= (doc-id->usize doc) (car active))) (rescan!))))
(register-hook 'document-closed
  (lambda (event)
    (define id (doc-id->usize (doc-closed-id event)))
    (set! painted (filter (lambda (entry) (not (= id (caar entry)))) painted))
    (set! preferences (filter (lambda (entry) (not (= id (caar entry)))) preferences))
    (when (and active (= id (car active))) (invalidate!))))
(register-hook 'document-focus-lost
  (lambda (doc)
    (set! active #f)
    (invalidate!)))

;; Steelix has no resize hook. Sample only the focused split and debounce
;; width changes without enabling automatic rendering for manual previews.
(define ticking? #f)
(define (tick!)
  (observe!)
  (define state (lookup painted active))
  (set! ticking? (or visible? (automatic?) (and state #t)))
  (when ticking? (enqueue-thread-local-callback-with-delay 100 tick!))
  (when (and state (not visible?) (not request) (not changed)
             (resize-needed? (display-state-width state) columns))
    (set! changed (current-milliseconds)))
  (when (and changed (due? changed (current-milliseconds) (hash-get options 'debounce-ms)))
    (start! (if (automatic?) 'auto 'resize))))

(define (wake! event)
  (unless ticking?
    (set! ticking? #t)
    (enqueue-thread-local-callback-with-delay 1 tick!)))
(register-hook 'document-opened wake!)
(register-hook 'post-command wake!)
(wake! #f)
