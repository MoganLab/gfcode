(define-library (gfcode view preview)
  (export make-markdown-preview make-diff-preview)
  (import (scheme base)
    (liii list)
    (liii string)
    (liii tui component)
    (only (liii tui terminal) terminal-size)
    (only (liii tui text-width) wrap-text truncate-to-width)
    (only (liii unicode) utf8-make-string)
    (only (liii path) path-join path->string path-read-text)
    (only (liii pi code utils shell) sanitize-display-text)
    (gfcode view diff)
    (gfcode view diff-list)
    (gfcode view markdown)
    (gfcode view ansi-lines)
    (gfcode view theme)
  ) ;import
  (begin
    (define (parse-markdown lines)
      (and (pair? lines)
        (not (any (lambda (line) (string-contains? line "\n")) lines))
        (let ((rows (catch #t (lambda () (%markdown-document-rows lines)) (lambda args #f))))
          (and (%markdown-rows? rows) (= (length lines) (length rows)) rows)
        ) ;let
      ) ;and
    ) ;define

    (define (wrapped-layout lines)
      (lambda (width) (append-map (lambda (line) (wrap-text line width)) lines))
    ) ;define

    (define (cached-layout render-lines)
      (let ((cached-width #f) (visual #f))
        (lambda (width)
          (unless (equal? cached-width width)
            (set! visual (list->vector (render-lines width)))
            (set! cached-width width)
          ) ;unless
          visual
        ) ;lambda
      ) ;let
    ) ;define

    (define (scroll-delta key step)
      (let ((k (if (char? key) (string key) key)))
        (cond
         ((or (memq k '(up k)) (equal? k "k")) -1)
         ((or (memq k '(down j)) (equal? k "j")) 1)
         ((eq? k 'page-up) (- step))
         ((or (memq k '(page-down space)) (equal? k " ")) step)
         (else 0)
        ) ;cond
      ) ;let
    ) ;define

    (define (indicator start end total)
      (if (< end total)
        (format #f "  (~D-~D/~D lines)" (+ start 1) end total)
        (format #f "  (~D/~D lines)" total total)
      ) ;if
    ) ;define

    (define (frame title body position width standalone? rows)
      (define (styled color text)
        (string-append color (truncate-to-width text width) %ansi-reset)
      ) ;define
      (define (wrapped color text)
        (map (lambda (part) (string-append color part %ansi-reset))
          (wrap-text text width)
        ) ;map
      ) ;define
      (define heading-color (string-append %fg-accent "\x1b;[1m"))
      (define heading (string-append " " title))
      (cond ((and standalone? (< rows 3)) body)
            (standalone?
              (append (list (styled heading-color heading))
                body
                (list (styled %fg-output
                        (string-append position
                          "  q/Esc quit  j/k ↑↓ scroll  Space/PgDn page  Tab size"
                        ) ;string-append
                      ) ;styled
                ) ;list
              ) ;append
            ) ;standalone?
            (else
              (let ((border (string-append %fg-border (utf8-make-string width #\─) %ansi-reset)))
                (append (list border "")
                  (wrapped heading-color heading)
                  '("")
                  body
                  (list (car (wrapped %fg-dim position)) "")
                  (wrapped %fg-output
                    " j/k ↑↓ scroll  Space/PgDn page  Tab size  Enter continue  Esc back"
                  ) ;wrapped
                  (list "" border)
                ) ;append
              ) ;let
            ) ;else
      ) ;cond
    ) ;define

    (define (make-read-only-preview term title render-lines on-finish height standalone?)
      (let ((layout (cached-layout render-lines))
            (label (sanitize-display-text title))
            (last-width #f)
            (offset 0)
           ) ;
        (define (capacity rows mode)
          (let ((target (if (eq? mode 'half) (quotient rows 2) rows)))
            (cond ((and standalone? (< rows 3)) (max 1 target))
                  (standalone? (max 1 (- target 2)))
                  ((eq? mode 'half) (max 1 (- target 9)))
                  (else (max 1 (- target 12)))
            ) ;cond
          ) ;let
        ) ;define
        (define (current-mode rows total)
          (cond ((not (eq? height 'auto)) height)
                ((<= total (capacity rows 'half)) 'half)
                (else 'full)
          ) ;cond
        ) ;define
        (define (move! total step delta)
          (set! offset (max 0 (min (+ offset delta) (- total step))))
        ) ;define
        (define (render comp width)
          (let* ((w (max 1 width))
                 (rows (cadr (terminal-size term)))
                 (visual (layout w))
                 (total (vector-length visual))
                 (step (capacity rows (current-mode rows total)))
                ) ;
            (set! last-width w)
            (move! total step 0)
            (let ((end (min total (+ offset step))))
              (frame label
                (vector->list visual offset end)
                (indicator offset end total)
                w
                standalone?
                rows
              ) ;frame
            ) ;let
          ) ;let*
        ) ;define
        (define (navigate! key)
          (let* ((size (terminal-size term))
                 (rows (cadr size))
                 (total
                   (vector-length
                     (layout (or last-width (max 1 (car size))))
                   ) ;vector-length
                 ) ;total
                 (mode (current-mode rows total))
                ) ;
            (if (eq? key 'tab)
              (begin
                (set! height (if (eq? mode 'half) 'full 'half))
                (move! total (capacity rows height) 0)
              ) ;begin
              (let ((step (capacity rows mode)))
                (move! total step (scroll-delta key step))
              ) ;let
            ) ;if
          ) ;let*
        ) ;define
        (define (input comp key)
          (cond ((eq? key 'enter) (on-finish #t))
                ((memq key '(escape ctrl-c)) (on-finish #f))
                ((and standalone? (member key '("q" #\q q))) (on-finish #f))
                (else (navigate! key))
          ) ;cond
          #t
        ) ;define
        (make-component :render render :handle-input input)
      ) ;let
    ) ;define

    (define* (make-markdown-preview term
               title
               lines
               on-finish
               (height 'half)
               (standalone? #f)
             ) ;make-markdown-preview
      (let* ((rows (parse-markdown lines))
             (render-lines (if rows
                             (lambda (width) (%markdown-visual-lines rows width standalone?))
                             (wrapped-layout (map sanitize-display-text lines))
                           ) ;if
             ) ;render-lines
            ) ;
        (make-read-only-preview term title render-lines on-finish height standalone?)
      ) ;let*
    ) ;define*

    (define max-file-rows 5)

    (define (file-render-lines file-lines)
      (let ((styled (catch #t
                      (lambda () (%highlight-diff-lines file-lines))
                      (lambda args (map sanitize-display-text file-lines))
                    ) ;catch
            ) ;styled
           ) ;
        (wrapped-layout styled)
      ) ;let
    ) ;define

    (define (read-worktree-file path)
      (catch #t
        (lambda ()
          (let ((text (path-read-text path)))
            (string-split (string-remove-suffix text "\n") "\n")
          ) ;let
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    (define (build-file-infos groups)
      (map
        (lambda (g)
          (let-values (((a r b) (%diff-file-stats g)))
            (list g (%diff-file-path g) (list a r b))
          ) ;let-values
        ) ;lambda
        groups
      ) ;map
    ) ;define

    (define (border-line w)
      (string-append %fg-border (utf8-make-string w #\─) %ansi-reset)
    ) ;define

    (define* (make-diff-preview term
               title
               lines
               on-finish
               (height 'full)
               (standalone? #t)
               (toplevel #f)
             ) ;make-diff-preview
      (let* ((groups (%split-diff-by-file lines))
             (base-infos
               (if (null? groups)
                 (list (list lines #f (list 0 0 #f)))
                 (build-file-infos groups)
               ) ;if
             ) ;base-infos
             (file-infos (list->vector base-infos))
             (file-stats (map caddr base-infos))
             (file-layouts
               (list->vector
                 (map
                   (lambda (info) (cached-layout (file-render-lines (car info))))
                   base-infos
                 ) ;map
               ) ;list->vector
             ) ;file-layouts
             (nfiles (vector-length file-infos))
             (label (sanitize-display-text title))
             (selected 0)
             (view-mode 'diff)
             (full-vec #f)
             (full-offset 0)
             (diff-offset 0)
             (last-width #f)
            ) ;
        (define (info i)
          (vector-ref file-infos i)
        ) ;define
        (define (path-of i)
          (cadr (info i))
        ) ;define
        (define (stats-of i)
          (caddr (info i))
        ) ;define
        (define (term-rows)
          (cadr (terminal-size term))
        ) ;define
        (define (list-rows)
          (min max-file-rows (max 0 (- (term-rows) 5)))
        ) ;define
        (define (body-cap)
          (max 1 (- (term-rows) 2 (list-rows) 2))
        ) ;define
        (define (clamp-offset total cap off)
          (max 0 (min off (max 0 (- total cap))))
        ) ;define
        (define (read-full-lines)
          (let ((path (path-of selected)))
            (and path
              toplevel
              (markdown-suffix? path)
              (read-worktree-file (path->string (path-join toplevel path)))
            ) ;and
          ) ;let
        ) ;define
        (define (ensure-full! w)
          (unless full-vec
            (let* ((ls (or (read-full-lines) '()))
                   (render (wrapped-layout (map sanitize-display-text ls)))
                   (vec (list->vector (render w)))
                  ) ;
              (set! full-vec vec)
              (set! full-offset 0)
            ) ;let*
          ) ;unless
        ) ;define
        (define (clear-full!)
          (set! full-vec #f)
        ) ;define
        (define (render-diff w cap)
          (let* ((layout (vector-ref file-layouts selected))
                 (visual (layout w))
                 (total (vector-length visual))
                 (off (clamp-offset total cap diff-offset))
                 (end (min total (+ off cap)))
                 (body (vector->list visual off end))
                ) ;
            (set! diff-offset off)
            (values (diff-title-line label (path-of selected) selected nfiles 'diff w) body)
          ) ;let*
        ) ;define
        (define (render-file w cap)
          (ensure-full! w)
          (let* ((total (vector-length full-vec))
                 (off (clamp-offset total cap full-offset))
                 (end (min total (+ off cap)))
                 (body (vector->list full-vec off end))
                ) ;
            (set! full-offset off)
            (values (diff-title-line label (path-of selected) selected nfiles 'file w) body)
          ) ;let*
        ) ;define
        (define (file-rows w)
          (let-values (((start end) (file-window selected nfiles (list-rows))))
            (let loop
              ((i start) (acc '()))
              (if (= i end)
                (reverse acc)
                (loop (+ i 1)
                  (cons (file-row (+ i 1) (path-of i) (stats-of i) w (= i selected)) acc)
                ) ;loop
              ) ;if
            ) ;let
          ) ;let-values
        ) ;define
        (define (render comp width)
          (let* ((w (max 1 width)) (cap (body-cap)))
            (set! last-width w)
            (let-values (((title body)
                          (if (eq? view-mode 'file) (render-file w cap) (render-diff w cap))
                         ) ;
                        ) ;
              (append (list title (border-line w))
                body
                (list (border-line w))
                (file-rows w)
                (list (summary-line file-stats w))
              ) ;append
            ) ;let-values
          ) ;let*
        ) ;define
        (define (switch-file! delta)
          (let ((next (max 0 (min (- nfiles 1) (+ selected delta)))))
            (unless (= next selected)
              (set! selected next)
              (set! diff-offset 0)
              (clear-full!)
            ) ;unless
          ) ;let
        ) ;define
        (define (scroll-diff! delta)
          (let* ((layout (vector-ref file-layouts selected))
                 (visual (layout (or last-width 80)))
                 (total (vector-length visual))
                 (cap (body-cap))
                 (off (clamp-offset total cap (+ diff-offset delta)))
                ) ;
            (set! diff-offset off)
          ) ;let*
        ) ;define
        (define (scroll-file! delta)
          (ensure-full! (or last-width 80))
          (let* ((total (vector-length full-vec))
                 (cap (body-cap))
                 (off (clamp-offset total cap (+ full-offset delta)))
                ) ;
            (set! full-offset off)
          ) ;let*
        ) ;define
        (define (scroll-body! delta)
          (if (eq? view-mode 'diff) (scroll-diff! delta) (scroll-file! delta))
        ) ;define
        (define (page! delta)
          (scroll-body! (* delta (body-cap)))
        ) ;define
        (define (toggle-view!)
          (if (eq? view-mode 'diff)
            (let ((ls (read-full-lines)))
              (when ls
                (set! view-mode 'file)
                (clear-full!)
                (set! full-offset 0)
              ) ;when
            ) ;let
            (begin
              (set! view-mode 'diff)
              (clear-full!)
            ) ;begin
          ) ;if
        ) ;define
        (define (is-key? key ch)
          (or (equal? key ch)
            (and (char? key)
              (string? ch)
              (= (string-length ch) 1)
              (char=? key (string-ref ch 0))
            ) ;and
          ) ;or
        ) ;define
        (define (input comp key)
          (cond ((memq key '(escape ctrl-c)) (on-finish #f))
                ((and standalone? (is-key? key "q")) (on-finish #f))
                ((eq? key 'enter) (on-finish #t))
                ((eq? key 'up) (switch-file! -1))
                ((eq? key 'down) (switch-file! 1))
                ((is-key? key "j") (scroll-body! 1))
                ((is-key? key "k") (scroll-body! -1))
                ((is-key? key "v") (toggle-view!))
                ((eq? key 'page-up) (page! -1))
                ((or (eq? key 'page-down) (eq? key 'space)) (page! 1))
                (else #f)
          ) ;cond
          #t
        ) ;define
        (make-component :render render :handle-input input)
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
