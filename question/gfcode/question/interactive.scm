;;
;; Goldfish Scheme port Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; question 工具的交互问卷组件：由插件提供，经通用 custom UI 请求在前台
;; 挂载。组件实现题目页、标签切换、选项、自定义输入、提交页与光标定位，
;; 完成后通过 done 回调返回选项索引/自定义文本向量或 #f（取消）。
;;
;; 与原 app/gfcode/app/interactive/questionnaire.scm 的前台组件行为对齐，
;; 但以 <extension-component> 记录形式暴露，不依赖 app 内部状态。
(define-library (gfcode question interactive)
  (export make-questionnaire-component)
  (import (scheme base)
    (liii json)
    (liii list)
    (liii string)
    (liii tui)
    (only (liii tui text-width) wrap-text)
    (liii unicode)
    (liii pi code core extensions)
  ) ;import
  (begin

    ;; 主题常量：与 (gfcode view theme) 的 pi dark 取值一致。question 域
    ;; 不依赖 view，故内联；若宿主将来经 <extension-theme> 暴露命名角色，
    ;; 再切换为 theme.fg 调用。
    (define %fg-accent "\x1b;[38;2;167;152;215m")
    (define %fg-added "\x1b;[38;2;104;183;141m")
    (define %fg-title "\x1b;[1m\x1b;[38;2;222;224;225m")
    (define %fg-warning "\x1b;[38;2;205;154;34m")
    (define %fg-output "\x1b;[38;2;157;165;169m")
    (define %ansi-reset "\x1b;[0m")

    (define (paint color text)
      (string-append color text %ansi-reset)
    ) ;define

    (define (muted text)
      (paint %fg-output text)
    ) ;define

    ;; 构造问卷组件：接收规范化题目向量与 done 回调，返回 <extension-component>。
    ;; done 由前台在用户提交/取消时调用，参数为答案向量或 #f。
    (define (make-questionnaire-component qs done)
      (let* ((n (vector-length qs)) (answers (make-vector n #f)) (tab 0) (idx 0) (ed #f))
        (define (q)
          (vector-ref qs tab)
        ) ;define
        (define (opts)
          (json-ref (q) "options")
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
          (if (= n 1) (done answers) (move (+ tab 1)))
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
        (define (render width)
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
              ((ls (render width)) (row 0))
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
              (done answers)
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
          (cond
           ((and ed (eq? key 'escape) (or (> (vector-length (opts)) 0) (> n 1)))
            (set! ed #f)
           ) ;
           ((memq key '(escape ctrl-c)) (done #f))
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
        (move 0)
        (make-extension-component
          :render render
          :handle-input (lambda (key) (handle-key key) #t)
          :cursor-position cursor-position
        ) ;make-extension-component
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
