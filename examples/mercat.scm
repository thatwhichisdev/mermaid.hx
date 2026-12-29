(require "mermaid/mermaid.scm")

(mermaid-configure!
  (hash 'provider '("mercat" "--format" "plain" "--width" width)
        'trim-start #t
        'min-width 20
        'max-width 120
        'mode 'inline
        'auto-render #f
        'debounce-ms 400))
