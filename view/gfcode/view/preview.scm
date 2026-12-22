(define-library (gfcode view preview)
  (export make-markdown-preview make-file-preview cached-layout wrapped-layout
    file-render-lines-from-name read-only-preview?
  ) ;export
  (import (scheme base)
    (liii list)
    (liii string)
    (liii tui component)
    (only (liii tui terminal) terminal-size)
    (only (liii tui text-width) wrap-text truncate-to-width)
    (only (liii unicode) utf8-make-string)
    (only (liii path) path path-join path->string path-read-text path-name)
    (only (liii pi code utils shell) sanitize-display-text)
    (only (liii highlight theme) default-breeze-dark-theme)
    (gfcode view diff)
    (gfcode view diff-list)
    (gfcode view file)
    (gfcode view markdown)
    (gfcode view ansi-lines)
    (gfcode view theme)
  ) ;import
  (begin
    (define %fg-brand-blue "\x1b;[38;2;54;180;229m")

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

    (define (markdown-render-lines lines standalone?)
      (let ((rows (parse-markdown lines)))
        (if rows
          (lambda (width) (%markdown-visual-lines rows width standalone?))
          (wrapped-layout (map sanitize-display-text lines))
        ) ;if
      ) ;let
    ) ;define

    ;; 根据 filename 选择渲染器：Markdown 专用、highlight 自动高亮或纯文本回退。
    (define (file-render-lines-from-name filename lines standalone?)
      (if (markdown-filename? filename)
        (markdown-render-lines lines standalone?)
        (highlight-file-layout lines
          (definition-for-file filename)
          (default-breeze-dark-theme)
        ) ;highlight-file-layout
      ) ;if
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

    (define (frame title body position width standalone? rows cancellable?)
      (define (styled color text)
        (string-append color (truncate-to-width text width) %ansi-reset)
      ) ;define
      (define (wrapped color text)
        (map (lambda (part) (string-append color part %ansi-reset))
          (wrap-text text width)
        ) ;map
      ) ;define
      (define heading-color
        (string-append (if (equal? title "plan.md") %fg-brand-blue %fg-accent)
          "\x1b;[1m"
        ) ;string-append
      ) ;define
      (define heading (string-append " " title))
      (cond ((and standalone? (< rows 3)) body)
            (standalone?
              (append (list (styled heading-color heading))
                body
                (list (styled %fg-output
                        (string-append position
                          (if cancellable?
                            "  q/Esc quit  j/k ↑↓ scroll  Space/PgDn page  Tab size"
                            "  j/k ↑↓ scroll  Space/PgDn page  Tab size"
                          ) ;if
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
                    (string-replace (if cancellable?
                                      " j/k ↑↓ scroll  Space/PgDn page  Tab size  Enter continue  Esc back"
                                      " j/k ↑↓ scroll  Space/PgDn page  Tab size  Enter continue"
                                    ) ;if
                      "Enter continue"
                      (string-append %fg-brand-blue "Enter continue" %fg-output)
                    ) ;string-replace
                  ) ;wrapped
                  (list "" border)
                ) ;append
              ) ;let
            ) ;else
      ) ;cond
    ) ;define

    (define (make-read-only-preview term title render-lines on-finish height
              standalone? cancellable?
            ) ;make-read-only-preview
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
                cancellable?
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
                ((and cancellable? (memq key '(escape ctrl-c))) (on-finish #f))
                ((and standalone? cancellable? (member key '("q" #\q q))) (on-finish #f))
                (else (navigate! key))
          ) ;cond
          #t
        ) ;define
        (let ((comp (make-component :render render :handle-input input)))
          (component-data-set! comp '(read-only-preview))
          comp
        ) ;let
      ) ;let
    ) ;define

    ;; 主循环据此区分只读预览与其它选择器：预览激活时 Esc 只交给预览处理，
    ;; 不触发全局任务中止。plan.md 回看在 install! 时把 'read-only-preview
    ;; 一并写入 component-data，故此处统一用 memq 判定。
    (define (read-only-preview? comp)
      (let ((data (and (component? comp) (component-data comp))))
        (and (pair? data) (memq 'read-only-preview data) #t)
      ) ;let
    ) ;define

    (define* (make-markdown-preview term
               title
               lines
               on-finish
               (height 'half)
               (standalone? #f)
               (cancellable? #t)
             ) ;make-markdown-preview
      (make-read-only-preview term
        title
        (markdown-render-lines lines standalone?)
        on-finish
        height
        standalone?
        cancellable?
      ) ;make-read-only-preview
    ) ;define*

    ;; 通用只读阅读器：根据 filename 自动选择 Markdown 专用渲染、
    ;; highlight 语法高亮或纯文本回退，复用 make-read-only-preview 的滚动与翻页。
    (define* (make-file-preview term
               filename
               lines
               on-finish
               (height 'full)
               (standalone? #t)
               (cancellable? #t)
             ) ;make-file-preview
      (make-read-only-preview term
        filename
        (file-render-lines-from-name filename lines standalone?)
        on-finish
        height
        standalone?
        cancellable?
      ) ;make-read-only-preview
    ) ;define*

  ) ;begin
) ;define-library
