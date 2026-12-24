;; Copyright (C) 2026 The Goldfish Scheme Authors. MIT License.
(define-library (gfcode view diff-preview)
  (export make-diff-preview)
  (import (scheme base)
    (liii list)
    (liii string)
    (liii tui component)
    (only (liii tui terminal) terminal-size)
    (only (liii unicode) utf8-make-string)
    (only (liii path) path path-join path->string path-name)
    (only (liii pi code utils shell) sanitize-display-text)
    (gfcode view diff)
    (gfcode view diff-list)
    (gfcode view file)
    (gfcode view preview)
    (gfcode view theme)
  ) ;import
  (begin
    (define max-file-rows 5)

    (define (file-render-lines file-lines)
      (wrapped-layout (catch #t
                        (lambda () (%highlight-diff-lines file-lines))
                        (lambda args (map sanitize-display-text file-lines))
                      ) ;catch
      ) ;wrapped-layout
    ) ;define

    (define (read-worktree-file path)
      (let-values (((text err) (read-view-file path)))
        (and text (string-split (string-remove-suffix text "\n") "\n"))
      ) ;let-values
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
             (full-layout #f)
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
        (define (list-rows)
          (min max-file-rows nfiles (max 0 (- (cadr (terminal-size term)) 5)))
        ) ;define
        (define (body-cap)
          (max 1 (- (cadr (terminal-size term)) 2 (list-rows) 2))
        ) ;define
        (define (clamp-offset total cap off)
          (max 0 (min off (max 0 (- total cap))))
        ) ;define
        (define (read-full-lines)
          (let ((path (path-of selected)))
            (and path
              toplevel
              (let ((full (path->string (path-join toplevel path))))
                (and (view-file-readable? full) (read-worktree-file full))
              ) ;let
            ) ;and
          ) ;let
        ) ;define
        (define (full-base-name)
          (let ((p (path-of selected)))
            (if p (path-name (path p)) p)
          ) ;let
        ) ;define
        (define (ensure-full!)
          (unless full-layout
            (set! full-layout
              (cached-layout (file-render-lines-from-name (full-base-name)
                               (or (read-full-lines) '())
                               standalone?
                             ) ;file-render-lines-from-name
              ) ;cached-layout
            ) ;set!
            (set! full-offset 0)
          ) ;unless
        ) ;define
        (define (clear-full!)
          (set! full-layout #f)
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
          (ensure-full!)
          (let* ((visual (full-layout w))
                 (total (vector-length visual))
                 (off (clamp-offset total cap full-offset))
                 (end (min total (+ off cap)))
                 (body (vector->list visual off end))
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
        (define (pad-body cap body)
          (let ((gap (- cap (length body))))
            (if (positive? gap) (append body (make-list gap "")) body)
          ) ;let
        ) ;define
        (define (render comp width)
          (let* ((w (max 1 width)) (cap (body-cap)))
            (set! last-width w)
            (let-values (((title body)
                          (if (eq? view-mode 'file) (render-file w cap) (render-diff w cap))
                         ) ;
                        ) ;
              (append (list title (border-line w))
                (pad-body cap body)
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
          (ensure-full!)
          (let* ((visual (full-layout (or last-width 80)))
                 (total (vector-length visual))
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
                ((or (eq? key 'page-down) (eq? key 'space) (is-key? key " ")) (page! 1))
                (else #f)
          ) ;cond
          #t
        ) ;define
        (let ((comp (make-component :render render :handle-input input)))
          (component-data-set! comp
            (list 'read-only-preview (cons 'preview-mode (lambda (w) 'full)))
          ) ;component-data-set!
          comp
        ) ;let
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
