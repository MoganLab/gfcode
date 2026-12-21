(define-library (gfcode app interactive questionnaire)
  (export make-questionnaire-port handle-questionnaire! dismiss-questionnaire!)
  (import (scheme base)
    (liii go)
    (liii uuid)
    (liii json)
    (liii list)
    (liii string)
    (liii tui)
    (only (liii tui text-width) wrap-text)
    (liii unicode)
    (only (gfcode app interactive views theme)
      %fg-accent
      %fg-added
      %fg-title
      %fg-warning
      %fg-output
      %ansi-reset
    ) ;only
    (liii tui component)
    (liii tui mouse)
    (gfcode app interactive app-mouse)
    (gfcode app interactive app-view)
    (gfcode app interactive state)
  ) ;import
  (begin
    (define (make-questionnaire-port events)
      (lambda (qs)
        (let ((id (uuid4)) (reply (make-chan 1)))
          ;; 无期限接收会挂起协程，dynamic-wind 的退出钩子会在挂起时提前关闭通道。
          (let ((r (and (chan-send! events (list 'questionnaire id reply qs)) (chan-recv! reply))
                ) ;r
               ) ;
            (chan-close! reply)
            (chan-send! events (list 'questionnaire_end id))
            (and (pair? r) (equal? id (car r)) (cadr r))
          ) ;let
        ) ;let
      ) ;lambda
    ) ;define
    (define (dismiss-questionnaire! app id)
      (let* ((sel (pi-app-active-selector app)) (data (and sel (component-data sel))))
        (when
          (and (pair? data)
            (eq? (car data) 'questionnaire)
            (or (not id) (equal? id (cadr data)))
          ) ;and
          ((caddr data) #f)
        ) ;when
      ) ;let*
    ) ;define
    (define (handle-questionnaire! app id reply qs)
      (let* ((n (vector-length qs)) (answers (make-vector n #f)) (tab 0) (idx 0) (ed #f))
        (define (send value)
          (catch #t (lambda () (chan-try-send! reply (list id value))) (lambda _ #f))
        ) ;define
        (define (finish value)
          (pi-app-selection-clear! app)
          (%pi-app-active-selector-set! app #f)
          (send value)
          ;; 后台问卷完成后，若 /view 阅读器被挂起则恢复
          (pi-app-restore-view! app)
          #t
        ) ;define
        (define (q)
          (vector-ref qs tab)
        ) ;define
        (define (opts)
          (json-ref (q) "options")
        ) ;define
        (define (paint color text)
          (string-append color text %ansi-reset)
        ) ;define
        (define (muted text)
          (paint %fg-output text)
        ) ;define
        (define (option-count)
          (+ (vector-length (opts)) (if (json-ref-boolean (q) "allowOther" #t) 1 0))
        ) ;define
        (define (option-row selected? s j)
          (let ((line (string-append (if (and selected? (zero? j)) "> " "  ") s)))
            (if selected? (paint %fg-accent line) line)
          ) ;let
        ) ;define
        (define (option-lines i width)
          (let* ((custom? (= i (vector-length (opts))))
                 (o (and (not custom?) (vector-ref (opts) i)))
                 (label (if o (json-ref o "label") (if ed "Type something… ✎" "Type something…"))
                 ) ;label
                 (desc (and o (json-ref-string o "description" "")))
                 (lines (wrap-text (format #f "~D. ~A" (+ i 1) label) (max 1 (- width 2))))
                ) ;
            (append
              (map (lambda (s j) (option-row (= i idx) s j)) lines (iota (length lines)))
              (if (and desc (not (string-null? desc)))
                (map (lambda (s) (muted (string-append "     " s)))
                  (wrap-text desc (max 1 (- width 5)))
                ) ;map
                '()
              ) ;if
            ) ;append
          ) ;let*
        ) ;define
        (define (tab-label i)
          (let* ((submit? (= i n))
                 (done?
                   (if submit?
                     (every (lambda (x) x) (vector->list answers))
                     (vector-ref answers i)
                   ) ;if
                 ) ;done?
                 (s
                   (if submit?
                     "✓ Submit"
                     (string-append (if done? "■ " "□ ") (json-ref (vector-ref qs i) "label"))
                   ) ;if
                 ) ;s
                ) ;
            (cond ((= i tab) (paint %fg-accent (string-append "[" s "]")))
                  (done? (paint %fg-added s))
                  (else (muted s))
            ) ;cond
          ) ;let*
        ) ;define
        (define (summary i)
          (let* ((question (vector-ref qs i))
                 (a (vector-ref answers i))
                 (text
                   (cond
                    ((integer? a) (json-ref (vector-ref (json-ref question "options") a) "label"))
                    ((string? a) (string-append "(wrote) " a))
                    (else (paint %fg-warning "Unanswered"))
                   ) ;cond
                 ) ;text
                ) ;
            (string-append " "
              (muted (string-append (json-ref question "label") ": "))
              text
            ) ;string-append
          ) ;let*
        ) ;define
        (define (move t)
          (set! tab (min n (max 0 t)))
          (set! idx
            (if (= tab n)
              0
              (let ((a (vector-ref answers tab)))
                (cond ((integer? a) a)
                      ((string? a) (vector-length (opts)))
                      (else 0)
                ) ;cond
              ) ;let
            ) ;if
          ) ;set!
          (set! ed #f)
        ) ;define
        (define (save v)
          (vector-set! answers tab v)
          (if (= n 1) (finish answers) (move (+ tab 1)))
        ) ;define
        (define (question-lines width)
          (let ((start (max 0 (- idx 9))))
            (append
              (list
                (paint %fg-title (string-append " " (json-ref (q) "prompt")))
                ""
              ) ;list
              (apply append
                (map (lambda (i) (option-lines i width))
                  (iota (min 10 (- (option-count) start)) start)
                ) ;map
              ) ;apply
              (if ed
                (append (list "" (muted " Your answer:")) (component-render ed width))
                '()
              ) ;if
            ) ;append
          ) ;let
        ) ;define
        (define (render comp width)
          (let* ((border (paint %fg-accent (utf8-make-string (max 1 width) #\─)))
                 (body
                   (if (= tab n)
                     (cons (paint %fg-title " Ready to submit") (map summary (iota n)))
                     (question-lines width)
                   ) ;if
                 ) ;body
                 (can-back?
                   (and ed (or (> (vector-length (opts)) 0) (> n 1)))
                 ) ;can-back?
                 (hint (cond (ed (if can-back?
                                   "Enter to save • Esc back • Ctrl+C cancel"
                                   "Enter to save • Esc cancel"
                                 ) ;if
                             ) ;ed
                             ((= tab n) "Enter to submit")
                             (else "↑↓ select • Enter confirm • Esc cancel")
                       ) ;cond
                 ) ;hint
                ) ;
            (append (list border)
              (if (> n 1)
                (append
                  (wrap-text
                    (string-append " ← " (string-join (map tab-label (iota (+ n 1))) "  ") " →")
                    width
                  ) ;wrap-text
                  '("")
                ) ;append
                '()
              ) ;if
              (apply append (map (lambda (s) (wrap-text s width)) body))
              (list "")
              (wrap-text
                (muted
                  (string-append " "
                    (if (and (> n 1) (not ed)) "Tab/←→ navigate • " "")
                    hint
                  ) ;string-append
                ) ;muted
                width
              ) ;wrap-text
              (list border)
            ) ;append
          ) ;let*
        ) ;define
        ;; 扫描问卷渲染输出，定位回答框反显软件光标的视觉行列，
        ;; 供整帧渲染把隐藏硬件光标对齐到同一单元格（IME 预编辑定位用）。
        (define (cursor-position width)
          (let ((marker "\x1b;[7m"))
            (let loop
              ((ls (render #f width)) (row 0))
              (if (null? ls)
                '(0 0)
                (let ((line (car ls)))
                  (let ((i (string-index line (lambda (c) (char=? c #\x1b)))))
                    (if (and i (string-contains? line marker))
                      (list row (display-width (strip-ansi (string-take line i))))
                      (loop (cdr ls) (+ row 1))
                    ) ;if
                  ) ;let
                ) ;let
              ) ;if
            ) ;let
          ) ;let
        ) ;define
        (define (enter)
          (cond
           ((= tab n)
            (when (every (lambda (x) x) (vector->list answers))
              (finish answers)
            ) ;when
           ) ;
           (ed
             (let ((s (string-trim-both (editor-text ed))))
               (unless (string-null? s)
                 (save s)
               ) ;unless
             ) ;let
           ) ;ed
           ((< idx (vector-length (opts))) (save idx))
           (else (set! ed (make-text-input "" :focused #t)))
          ) ;cond
        ) ;define
        (define (handle-key key)
          (pi-app-selection-clear! app)
          (cond
           ((and ed (eq? key 'escape) (or (> (vector-length (opts)) 0) (> n 1)))
            (set! ed #f)
           ) ;
           ((memq key '(escape ctrl-c)) (finish #f))
           ((eq? key 'enter) (enter))
           (ed (component-handle-input ed key))
           ((eq? key 'left) (move (- tab 1)))
           ((and (> n 1) (eq? key 'tab)) (move (modulo (+ tab 1) (+ n 1))))
           ((and (> n 1) (eq? key 'right)) (move (+ tab 1)))
           ((= tab n) #t)
           ((eq? key 'up) (set! idx (max 0 (- idx 1))))
           ((eq? key 'down) (set! idx (min (- (option-count) 1) (+ idx 1))))
          ) ;cond
        ) ;define
        (define (input comp key)
          (cond ((mouse-event? key) (pi-app-handle-selection-mouse! app key))
                ((and (eq? key 'ctrl-c) (pi-app-selection-active? app))
                 (pi-app-copy-selection! app)
                ) ;
                (else (handle-key key))
          ) ;cond
          #t
        ) ;define
        (cond ((chan-closed? reply) #f)
              ((pi-app-active-selector app)
               (cond
                ((pi-app-view-active? app)
                 ;; /view 阅读器激活时，暂存阅读器再展示问卷
                 (pi-app-suspend-view! app)
                 (pi-app-selection-clear! app)
                 (move 0)
                 (let ((comp (make-component :render render :handle-input input)))
                   (component-data-set! comp (list 'questionnaire id finish cursor-position))
                   (%pi-app-active-selector-set! app comp)
                 ) ;let
                ) ;
                (else (send #f))
               ) ;cond
              ) ;
              (else (pi-app-selection-clear! app)
                (move 0)
                (let ((comp (make-component :render render :handle-input input)))
                  (component-data-set! comp (list 'questionnaire id finish cursor-position))
                  (%pi-app-active-selector-set! app comp)
                ) ;let
              ) ;else
        ) ;cond
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
