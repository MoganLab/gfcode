(define-library (gfcode view cli)
  (export main run-view-cli)
  (import (scheme base)
    (scheme char)
    (scheme process-context)
    (scheme write)
    (only (liii path) path-file? path-name path-read-text path-suffix)
    (only (liii string) string-split string-remove-suffix)
    (only (liii sys) stdin-tty? stdout-tty?)
    (only (liii time) sleep)
    (liii tui alt-screen)
    (liii tui component)
    (liii tui terminal)
    (only (liii pi code utils shell) sanitize-display-text)
    (gfcode view preview)
  ) ;import
  (begin
    (define usage "Usage: gf view <file.md>\n")

    (define (show-document term title text)
      (let* ((screen (make-alt-screen term))
             (done? #f)
             (lines (string-split (string-remove-suffix text "\n") "\n"))
             (preview (make-markdown-preview term
                        title
                        lines
                        (lambda (result) (set! done? #t))
                        :height      'full
                        :standalone? #t
                      ) ;make-markdown-preview
             ) ;preview
            ) ;
        (define (render!)
          (alt-screen-render! screen
            (component-render preview (car (terminal-size term)))
          ) ;alt-screen-render!
        ) ;define
        (dynamic-wind (lambda () (terminal-enter-raw-mode! term))
          (lambda ()
            (terminal-enter-alt-screen! term)
            (terminal-hide-cursor! term)
            (alt-screen-resize-check! screen)
            (render!)
            (let loop
              ()
              (let ((key (terminal-poll-key term)))
                (when key
                  (component-handle-input preview key)
                ) ;when
                (unless done?
                  (if (or (alt-screen-resize-check! screen) key) (render!) (sleep 0.02))
                  (loop)
                ) ;unless
              ) ;let
            ) ;let
          ) ;lambda
          (lambda ()
            (terminal-exit-raw-mode! term)
            (terminal-exit-alt-screen! term)
            (terminal-show-cursor! term)
            (terminal-flush term)
          ) ;lambda
        ) ;dynamic-wind
      ) ;let*
    ) ;define

    (define (fail message status)
      (display (string-append "gf view: " message "\n") *stderr*)
      status
    ) ;define

    (define (view-file file term)
      (let ((text
              (guard (e ((file-error? e) #f))
                (and (path-file? file) (path-read-text file))
              ) ;guard
            ) ;text
           ) ;
        (cond
         ((not text)
          (fail (string-append "cannot read file: " (sanitize-display-text file)) 1)
         ) ;
         (term (show-document term (path-name file) text) 0)
         (else (display (sanitize-display-text text)) 0)
        ) ;cond
      ) ;let
    ) ;define

    (define* (run-view-cli args (terminal #f))
      (cond
       ((or (equal? args '("-h")) (equal? args '("--help")))
        (display usage)
        (display "Read a Markdown file. j/k or arrows scroll, Space/PgDn/PgUp page, Tab resizes, q/Esc/Enter quits.\n"
        ) ;display
        0
       ) ;
       ((not (= (length args) 1)) (display usage *stderr*) 2)
       ((not (string-ci=? (path-suffix (car args)) ".md"))
        (fail "expected a Markdown (.md) file" 2)
       ) ;
       (else (view-file (car args) terminal))
      ) ;cond
    ) ;define*

    (define (main)
      (let* ((raw (cdr (command-line)))
             (args
               (cond
                ((and (pair? raw) (member (car raw) '("view" "view.exe"))) (cdr raw))
                ((and (pair? raw) (equal? (car raw) "run") (pair? (cdr raw))) (cddr raw))
                (else raw)
               ) ;cond
             ) ;args
            ) ;
        (exit (run-view-cli args (and (stdin-tty?) (stdout-tty?) (make-standard-terminal)))
        ) ;exit
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
