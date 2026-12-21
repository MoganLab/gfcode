(define-library (gfcode view cli)
  (export main run-view-cli)
  (import (scheme base)
    (scheme char)
    (scheme process-context)
    (scheme write)
    (only (liii path) path-file? path-name path-read-text path-suffix)
    (only (liii string)
      string-split
      string-remove-suffix
      string-starts?
      string-trim-both
    ) ;only
    (only (liii sys) stdin-tty? stdout-tty?)
    (only (liii time) sleep)
    (liii tui alt-screen)
    (liii tui component)
    (liii tui terminal)
    (only (liii pi code utils shell) sanitize-display-text)
    (gfcode view git)
    (gfcode view preview)
  ) ;import
  (begin
    (define usage "Usage: gf view <file.md>\n       gf view --ref <ref>\n")

    (define (show-document term make-preview title text . extra-args)
      (let* ((screen (make-alt-screen term))
             (done? #f)
             (lines (string-split (string-remove-suffix text "\n") "\n"))
             (preview
               (apply make-preview
                 (append (list term title lines (lambda (result) (set! done? #t)))
                   (list :height 'full :standalone? #t)
                   extra-args
                 ) ;append
               ) ;apply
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

    (define (view-document term make-preview title text)
      (if term
        (show-document term make-preview title text)
        (display (sanitize-display-text text))
      ) ;if
      0
    ) ;define

    (define (view-ref ref term)
      (let-values (((text err) (read-git-diff ref)))
        (cond (err (fail err 1))
              ((string=? text "") (display "No diff.\n") 0)
              (term (show-document term
                      make-diff-preview
                      (string-append "Git Diff: " ref)
                      text
                      :toplevel (git-toplevel)
                    ) ;show-document
                0
              ) ;term
              (else (display (sanitize-display-text text)) 0)
        ) ;cond
      ) ;let-values
    ) ;define

    (define (view-file file term)
      (let ((text
              (guard (e ((file-error? e) #f))
                (and (path-file? file) (path-read-text file))
              ) ;guard
            ) ;text
           ) ;
        (if text
          (view-document term make-markdown-preview (path-name file) text)
          (fail (string-append "cannot read file: " (sanitize-display-text file)) 1)
        ) ;if
      ) ;let
    ) ;define

    (define* (run-view-cli args (terminal #f))
      (cond
       ((or (equal? args '("-h")) (equal? args '("--help")))
        (display usage)
        (display "Read a Markdown file or a highlighted Git diff without editing.\n")
        (display "  --ref <ref>  Compare the working tree to a Git ref (e.g. main or HEAD).\n"
        ) ;display
        (display "               If unchanged, print 'No diff.' and exit without opening the reader.\n"
        ) ;display
        (display "Non-terminal input or output: print plain text.\n")
        (display "In the diff viewer: ↑/↓ switch files, j/k scroll, v view file, q/Esc quit.\n"
        ) ;display
        (display "  Space or PageDown (PgDn): page down; PageUp (PgUp): page up.\n")
        0
       ) ;
       ((and (pair? args) (string=? (car args) "--ref"))
        (if
          (or (not (= (length args) 2))
            (string=? (string-trim-both (cadr args)) "")
            (string-starts? (cadr args) "-")
          ) ;or
          (fail "--ref requires a single Git reference" 2)
          (view-ref (cadr args) terminal)
        ) ;if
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
