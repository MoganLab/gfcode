;; Copyright (C) 2026 The Goldfish Scheme Authors. MIT License.
(define-library (gfcode view todo)
  (export todo-compact-lines todo-full-lines)
  (import (scheme base)
    (only (liii string)
      string-append
      string-contains?
      string-replace
      make-string
      string-null?
    ) ;only
    (only (liii list) append-map any iota)
    (only (liii tui text-width) display-width truncate-to-width wrap-text)
    (gfcode view theme)
    (gfcode view todo-item)
  ) ;import
  (begin
    (define %strikethrough "\x1b;[9m")
    (define %bold "\x1b;[1m")

    (define (clamp lo hi x)
      (max lo (min hi x))
    ) ;define

    (define (single-line text)
      (string-replace (string-replace text "\n" " ") "\r" " ")
    ) ;define

    (define (status-symbol status)
      (case status
       ((pending) "☐")
       ((in-progress) "▶")
       ((done) "☑")
       ((skipped) "−")
       ((failed) "✗")
       ((unconfirmed) "?")
       (else "☐")
      ) ;case
    ) ;define

    (define (status-style status)
      (case status
       ((done) (string-append %fg-added %strikethrough))
       ((in-progress) (string-append %fg-accent %bold))
       ((skipped) %fg-dim)
       ((failed) %fg-removed)
       ((unconfirmed) %fg-dim)
       (else "")
      ) ;case
    ) ;define

    (define (done? status)
      (eq? status 'done)
    ) ;define

    (define (any-severity? items)
      (any (lambda (i) (and (todo-item-severity i) #t)) items)
    ) ;define

    (define (any-location? items)
      (any (lambda (i) (and (todo-item-location i) #t)) items)
    ) ;define

    (define (max-display-width strs)
      (apply max (cons 0 (map display-width strs)))
    ) ;define

    (define (pad-right text width)
      (string-append text
        (make-string (max 0 (- width (display-width text))) #\space)
      ) ;string-append
    ) ;define

    (define (number-label item)
      (string-append "#" (number->string (todo-item-id item)))
    ) ;define

    (define (compact-row item width align)
      (let* ((sym (status-symbol (todo-item-status item)))
             (num (number-label item))
             (sev (or (todo-item-severity item) ""))
             (loc (or (todo-item-location item) ""))
             (style (status-style (todo-item-status item)))
             (sev-cell (if (car align) (pad-right sev (cadr align)) sev))
             (loc-cell (if (caddr align) (pad-right loc (cadddr align)) loc))
             (left (string-append " " sym " " num "  "))
             (mid
               (if (car align)
                 (string-append sev-cell
                   "  "
                   (if (caddr align) (string-append loc-cell "  ") "")
                 ) ;string-append
                 (if (caddr align) (string-append loc-cell "  ") "")
               ) ;if
             ) ;mid
             (left-w (display-width (string-append left mid)))
             (title-w (max 1 (- width left-w 1)))
             (title (single-line (todo-item-title item)))
             (title-cell (truncate-to-width title title-w))
             (body (string-append style title-cell %ansi-reset))
             (line (string-append left mid body))
            ) ;
        (truncate-to-width line width)
      ) ;let*
    ) ;define

    (define (anchor-index items)
      (let loop
        ((xs items) (i 0))
        (cond ((null? xs) #f)
              ((todo-current? (car xs)) i)
              (else (loop (cdr xs) (+ i 1)))
        ) ;cond
      ) ;let
    ) ;define

    (define (first-pending-index items)
      (let loop
        ((xs items) (i 0))
        (cond ((null? xs) 0)
              ((eq? (todo-item-status (car xs)) 'pending) i)
              (else (loop (cdr xs) (+ i 1)))
        ) ;cond
      ) ;let
    ) ;define

    (define (compact-window items max-items)
      (let* ((total (length items))
             (n (min max-items total))
             (anchor (or (anchor-index items) (first-pending-index items)))
             (half (quotient n 2))
             (start (clamp 0 (max 0 (- total n)) (- anchor half)))
             (end (min total (+ start n)))
            ) ;
        (values start (max start end))
      ) ;let*
    ) ;define

    (define (fold-hint hidden width)
      (truncate-to-width (string-append %fg-dim
                           "... 还有 "
                           (number->string hidden)
                           " 项 · /todos 查看全部"
                           %ansi-reset
                         ) ;string-append
        width
      ) ;truncate-to-width
    ) ;define

    (define (todo-compact-lines items width . rest)
      (let ((max-lines (if (pair? rest) (car rest) 6)))
        (if
          (or (null? items)
            (not (and (exact-integer? width) (positive? width)))
            (not (and (exact-integer? max-lines) (positive? max-lines)))
          ) ;or
          '()
          (let* ((total (length items))
                 (align
                   (list (any-severity? items)
                     (if (any-severity? items)
                       (max-display-width
                         (map (lambda (i) (or (todo-item-severity i) "")) items)
                       ) ;max-display-width
                       0
                     ) ;if
                     (any-location? items)
                     (if (any-location? items)
                       (max-display-width
                         (map (lambda (i) (or (todo-item-location i) "")) items)
                       ) ;max-display-width
                       0
                     ) ;if
                   ) ;list
                 ) ;align
                 (need-hint (> total (max 0 (- max-lines 1))))
                 (hint-rows (if need-hint 1 0))
                 (item-rows (max 0 (- max-lines hint-rows)))
                 (max-items (if (and need-hint (= max-lines 1)) 1 item-rows))
                 (max-items (min max-items total))
                ) ;
            (if (zero? max-items)
              '()
              (let-values (((start end) (compact-window items max-items)))
                (let ((rows
                        (map (lambda (i) (compact-row (list-ref items i) width align))
                          (iota (- end start) start)
                        ) ;map
                      ) ;rows
                      (hidden (- total (- end start)))
                     ) ;
                  (if (and need-hint (> hidden 0) (< (length rows) max-lines))
                    (append rows (list (fold-hint hidden width)))
                    rows
                  ) ;if
                ) ;let
              ) ;let-values
            ) ;if
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (full-header-line item width align)
      (let* ((sym (status-symbol (todo-item-status item)))
             (num (number-label item))
             (sev (or (todo-item-severity item) ""))
             (loc (or (todo-item-location item) ""))
             (style (status-style (todo-item-status item)))
             (sev-cell (if (car align) (pad-right sev (cadr align)) sev))
             (loc-cell (if (caddr align) (pad-right loc (cadddr align)) loc))
             (left (string-append " " sym " " num "  "))
             (mid
               (if (car align)
                 (string-append sev-cell
                   "  "
                   (if (caddr align) (string-append loc-cell "  ") "")
                 ) ;string-append
                 (if (caddr align) (string-append loc-cell "  ") "")
               ) ;if
             ) ;mid
             (prefix (string-append left mid))
             (left-w (display-width prefix))
             (title (single-line (todo-item-title item)))
             (narrow-prefix? (> left-w (- width 12)))
            ) ;
        (if narrow-prefix?
          (let ((indent (if (>= width 4) "  " "")))
            (cons (truncate-to-width (string-append style prefix %ansi-reset) width)
              (map (lambda (part)
                     (truncate-to-width (string-append style indent part %ansi-reset) width)
                   ) ;lambda
                (wrap-text title (max 2 (- width (string-length indent))))
              ) ;map
            ) ;cons
          ) ;let
          (let* ((title-w (max 2 (- width left-w)))
                 (parts (wrap-text title title-w))
                 (indent (make-string left-w #\space))
                ) ;
            (map (lambda (line) (truncate-to-width (string-append style line %ansi-reset) width))
              (cons (string-append prefix (car parts))
                (map (lambda (p) (string-append indent p)) (cdr parts))
              ) ;cons
            ) ;map
          ) ;let*
        ) ;if
      ) ;let*
    ) ;define

    (define (full-description-lines item width)
      (let ((desc (todo-item-description item)))
        (if (or (not desc) (string-null? desc))
          '()
          (let ((indent "    ") (body-w (max 2 (- width 4))) (clean (single-line desc)))
            (map (lambda (line) (string-append %fg-dim indent line %ansi-reset))
              (wrap-text clean body-w)
            ) ;map
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (todo-full-lines items width)
      (if
        (or (null? items) (not (and (exact-integer? width) (positive? width))))
        '()
        (let ((align
                (list (any-severity? items)
                  (if (any-severity? items)
                    (max-display-width
                      (map (lambda (i) (or (todo-item-severity i) "")) items)
                    ) ;max-display-width
                    0
                  ) ;if
                  (any-location? items)
                  (if (any-location? items)
                    (max-display-width
                      (map (lambda (i) (or (todo-item-location i) "")) items)
                    ) ;max-display-width
                    0
                  ) ;if
                ) ;list
              ) ;align
             ) ;
          (append-map (lambda (item)
                        (append (full-header-line item width align) (full-description-lines item width))
                      ) ;lambda
            items
          ) ;append-map
        ) ;let
      ) ;if
    ) ;define
  ) ;begin
) ;define-library
