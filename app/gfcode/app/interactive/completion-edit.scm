(define-library (gfcode app interactive completion-edit)
  (export completion-edit-plan apply-completion-edit!)
  (import (scheme base)
    (liii tui editor component)
    (liii unicode)
    (liii string)
    (gfcode app interactive completion-context)
  ) ;import
  (begin
    (define (apply-completion-edit! editor plan)
      (apply editor-replace-range! editor plan)
    ) ;define

    (define (completion-edit-plan lines row col context value directory?)
      (let* ((kind (car context))
             (start (list-ref context 4))
             (line (list-ref lines row))
             (path? (memq kind '(path at-file)))
             (quoted? (and path? (or (list-ref context 3) (completion-needs-quotes? value))))
             (dir-suffix
               (if (and directory? (not (string-ends? value "/"))) "/" "")
             ) ;dir-suffix
             (quote-mark (if quoted? "\"" ""))
             (text
               (cond ((eq? kind 'command) (string-append "/" value " "))
                     ((eq? kind 'argument) value)
                     (else
                       (string-append (if (eq? kind 'at-file) "@" "")
                         quote-mark
                         value
                         dir-suffix
                         quote-mark
                         (if (and (eq? kind 'at-file) (not directory?)) " " "")
                       ) ;string-append
                     ) ;else
               ) ;cond
             ) ;text
             (consume? (and quoted?
                         (< col (utf8-string-length line))
                         (char=? (utf8-string-ref line col) #\")
                       ) ;and
             ) ;consume?
             (offset (- (utf8-string-length text) (if (and quoted? directory?) 1 0)))
            ) ;
        (list row start (if consume? (+ col 1) col) text offset)
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
