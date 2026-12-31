;; pi-review-preview
;; 预览并按严重程度、自定义编号选择问题，或选择不修复结束审阅。
;;
;; 语法
;; ----
;; (pi-review-preview findings ui)
;;
;; 参数
;; ----
;; findings : 问题列表；ui : 宿主交互过程。
;;
;; 返回值
;; ----
;; 带原编号的问题列表；选择「不修复，结束审阅」、取消预览时为 #f。
;; 选择「不修复，结束审阅」后不重新打开报告预览；选择菜单按 Esc 返回 #f 时回到报告预览。
;; 无问题或解析失败时菜单只含「结束审阅」「重新审阅」；选择「重新审阅」返回符号 rerun-review。
;; 非法自定义编号重试；选择菜单通过 ui 的额外 options 参数传入
;; ((escape-hint . "Esc back") (escape-no-abort . #t) (timeout . #f))。
;; preview、select、editor 通过共享 arity 适配器支持旧版固定 3 参数回调
;; (ui key title value) 与新版 4 参数/变参回调。UI 请求抛出 extension-ui-cancelled
;; （退出关闭 dismiss）或在 pi-aborted? 时按 Esc 返回，预览直接返回 #f 而不重开。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../guard" "../question")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii string)
  (liii go)
  (liii tui)
  (liii tui component)
  (gfcode view preview)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (liii pi ai abort)
  (gfcode code-review preview)
  (gfcode code-review parse)
) ;import
(check-set-mode! 'report-failed)

(define fs
  (map (lambda (s) (make-pi-review-finding s "a"))
    '("INFO" "CRITICAL" "HIGH" "MEDIUM" "INFO" "INFO" "INFO")
  ) ;map
) ;define

(define full-options
  '("修复 Critical + High (2)" "不修复，结束审阅"
    "修复 Critical (1)" "修复所有问题 (7)" "自定义修复"
    "切换到 /review --auto 自动修复高优问题")
) ;define

(define (choose answers)
  (define (ui key title value . rest)
    (let ((answer (car answers)))
      (set! answers (cdr answers))
      (case key
       ((preview) (check-true (string-contains? (car value) "Code Review")))
       ((select
        ) ;select
        (check title => "选择如何处理审阅结果")
        (check rest
          =>
          '(((escape-hint . "Esc back") (escape-no-abort . #t) (timeout . #f)))
        ) ;check
        (check value => full-options)
       ) ;
       ((editor) (check value => "") (check (length rest) => 1))
      ) ;case
      (if (number? answer) (list-ref value answer) answer)
    ) ;let
  ) ;define
  (let ((res (pi-review-preview fs ui)))
    (check answers => '())
    (and res (map car res))
  ) ;let
) ;define
(check (choose '(#f)) => #f)
(check (choose '(#t 1)) => #f)
(check (choose '(#t #f #t 0)) => '(1 2))
(check (choose '(#t 0)) => '(1 2))
(check (choose '(#t 2)) => '(1))
(check (choose '(#t 3)) => '(1 2 3 4 5 6 7))
(check (choose '(#t 4 "1,3,5-7")) => '(1 3 5 6 7))
(check (choose '(#t 4 "" " " "0" "8" "-2" "2-" "5-2" "1,2," "1,,2" "1-2-3" "1.0"
                 "1,9" "a" "3, 1-3, 1")
       ) ;choose
  =>
  '(1 2 3)
) ;check

(define (menu-options-and-default findings answer)
  (let ((seen '()))
    (define (ui key title value . rest)
      (case key
       ((preview) #t)
       ((select) (set! seen value) (list-ref value answer))
      ) ;case
    ) ;define
    (let ((res (pi-review-preview findings ui)))
      (values seen (and res (map car res)))
    ) ;let
  ) ;let
) ;define

(let-values (((opts picked)
              (menu-options-and-default (map (lambda (s) (make-pi-review-finding s "a")) '("CRITICAL"
                                                                                           "MEDIUM"))
                0
              ) ;menu-options-and-default
             ) ;
            ) ;
  (check opts
    =>
    '("修复 Critical (1)" "不修复，结束审阅" "修复所有问题 (2)"
      "自定义修复" "切换到 /review --auto 自动修复高优问题")
  ) ;check
  (check picked => '(1))
) ;let-values

(let-values (((opts picked)
              (menu-options-and-default (map (lambda (s) (make-pi-review-finding s "a")) '("INFO"
                                                                                           "HIGH"))
                0
              ) ;menu-options-and-default
             ) ;
            ) ;
  (check opts
    =>
    '("修复 High (1)" "不修复，结束审阅" "修复所有问题 (2)"
      "自定义修复" "切换到 /review --auto 自动修复高优问题")
  ) ;check
  (check picked => '(1))
) ;let-values

(let-values (((opts picked)
              (menu-options-and-default (map (lambda (s) (make-pi-review-finding s "a")) '("MEDIUM"
                                                                                           "INFO"))
                0
              ) ;menu-options-and-default
             ) ;
            ) ;
  (check opts
    =>
    '("不修复，结束审阅" "修复所有问题 (2)" "自定义修复"
      "切换到 /review --auto 自动修复高优问题")
  ) ;check
  (check picked => #f)
) ;let-values

;; 无问题或解析失败：按 Enter（预览返回 #t）也弹出「结束审阅」「重新审阅」菜单

(define (non-fixable-answers answers)
  (let ((seen '()))
    (define (ui key title value . rest)
      (case key
       ((preview) #t)
       ((select
        ) ;select
        (let ((answer (car answers)))
          (set! answers (cdr answers))
          (set! seen value)
          (check rest
            =>
            '(((escape-hint . "Esc back") (escape-no-abort . #t) (timeout . #f)))
          ) ;check
          answer
        ) ;let
       ) ;
      ) ;case
    ) ;define
    (values (pi-review-preview '() ui) seen)
  ) ;let
) ;define

(let-values (((res opts) (non-fixable-answers '("结束审阅"))))
  (check res => #f)
  (check opts => '("结束审阅" "重新审阅"))
) ;let-values
(let-values (((res opts) (non-fixable-answers '("重新审阅"))))
  (check res => 'rerun-review)
  (check opts => '("结束审阅" "重新审阅"))
) ;let-values

(let ((seen '()) (answers '(#f "重新审阅")))
  (define (ui key title value . rest)
    (if (eq? key 'select)
      (let ((choice (car answers)))
        (set! answers (cdr answers))
        (set! seen value)
        choice
      ) ;let
      #t
    ) ;if
  ) ;define
  (let ((res (pi-review-preview (pi-parse-review-findings "bad") ui)))
    (check res => 'rerun-review)
    (check seen => '("结束审阅" "重新审阅"))
  ) ;let
) ;let

(let ((res
        (let ((answers '(#t 5)))
          (define (ui key title value . rest)
            (let ((answer (car answers)))
              (set! answers (cdr answers))
              (if (number? answer) (list-ref value answer) answer)
            ) ;let
          ) ;define
          (pi-review-preview fs ui)
        ) ;let
      ) ;res
     ) ;
  (check res => '(auto))
) ;let

;; 自定义输入框按 Esc（返回 #f）回到选择菜单，而不是直接退出
(let ((keys '()))
  (define (ui key title value . rest)
    (set! keys (append keys (list key)))
    (case key
     ((preview) #t)
     ((select
      ) ;select
      (if (member 'editor keys) "不修复，结束审阅" "自定义修复")
     ) ;
     ((editor) #f)
    ) ;case
  ) ;define
  (check (pi-review-preview fs ui) => #f)
  (check keys => '(preview select editor select))
) ;let

;; 真实 UI 通道 + 极短后台超时：预览停留超过超时后按 Enter 仍出菜单，Esc 回报告，反复往返

(define (run-review-ui-task events answers results)
  (let ((ui (make-extension-ui events answers 30)))
    (chan-send! results
      (pi-review-preview (list (make-pi-review-finding "HIGH" "a.scm"))
        (lambda (key . args) (apply (cdr (assq key ui)) args))
      ) ;pi-review-preview
      1000
    ) ;chan-send!
  ) ;let
) ;define

(let* ((events (make-chan 16))
       (answers (make-chan 1))
       (results (make-chan 1))
       (vt (make-virtual-terminal :width 100 :height 40))
       (app (make-pi-app :terminal vt))
      ) ;
  (pi-abort-reset!)
  (go (run-review-ui-task events answers results))

  (define (open-preview!)
    (let ((ev (chan-recv! events 1000 #f)))
      (check (caddr ev) => "Code Review · Enter 选择修复")
      (apply handle-extension-ui! app (cdr ev))
      (check-true (read-only-preview? (pi-app-active-selector app)))
    ) ;let
  ) ;define

  (open-preview!)
  ;; 超过 30ms 默认超时 10 倍后再按 Enter：后台仍在等待
  (pi-abort-wait 0.4)
  (check (chan-try-recv! results 'waiting) => 'waiting)

  (let loop
    ((n 0))
    (when (< n 3)
      (pi-app-handle-input! app 'enter)
      (let ((ev (chan-recv! events 1000 #f)))
        (check (cadr ev) => 'select)
        (check (list-ref ev 4)
          =>
          '((escape-hint . "Esc back") (escape-no-abort . #t) (timeout . #f))
        ) ;check
        (apply handle-extension-ui! app (cdr ev))
      ) ;let
      (let* ((sel (pi-app-active-selector app)) (lines (component-render sel 100)))
        (check-true (extension-ui-escape-no-abort? sel))
        (check-false (extension-ui-escape-disabled? sel))
        (check-true (any (lambda (l) (string-contains? l "Esc back")) lines))
      ) ;let*
      ;; Esc 返回阅读器（菜单回传 #f，后台重新发 preview）
      (pi-app-handle-input! app 'escape)
      (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
      (open-preview!)
      (loop (+ n 1))
    ) ;when
  ) ;let

  ;; 最终选择「不修复，结束审阅」
  (pi-app-handle-input! app 'enter)
  (let ((ev (chan-recv! events 1000 #f)))
    (apply handle-extension-ui! app (cdr ev))
  ) ;let
  (pi-app-handle-input! app 'down)
  (pi-app-handle-input! app 'enter)
  (check (chan-recv! results 1000 'missing) => #f)
  (check (pi-app-active-selector app) => #f)
  (pi-abort-reset!)
) ;let*

;; 处理菜单排在另一个选择器之后时退出：不应把关闭当作 Esc 再发一次预览。
(let* ((events (make-chan 4))
       (results (make-chan 1))
       (app (make-pi-app :terminal (make-virtual-terminal :width 100 :height 40)))
       (other (make-chan 1))
      ) ;
  (go (run-review-ui-task events (make-chan 1) results))
  (let ((preview (chan-recv! events 1000 #f)))
    (check (cadr preview) => 'preview)
    (apply handle-extension-ui! app (cdr preview))
    (pi-app-handle-input! app 'enter)
  ) ;let
  (handle-extension-ui! app 'select "other" '("x") other)
  (let ((menu (chan-recv! events 1000 #f)) (active (pi-app-active-selector app)))
    (check (cadr menu) => 'select)
    (apply handle-extension-ui! app (cdr menu))
    (check-true (eq? active (pi-app-active-selector app)))
  ) ;let
  (dismiss-extension-ui-requests! app)
  (check (chan-recv! results 1000 'missing) => #f)
  (let ((extra (chan-try-recv! events #f)))
    (check (and extra (cadr extra)) => #f)
    (when extra
      (chan-close! (car (reverse extra)))
    ) ;when
  ) ;let
  (check (pi-app-active-selector app) => #f)
) ;let*

(let* ((keys '()) (answers '("自定义修复" "1")))
  (define (legacy-ui key title value)
    (set! keys (append keys (list key)))
    (cond ((eq? key 'preview) #t)
          ((eq? key 'select) (let ((c (car answers))) (set! answers (cdr answers)) c))
          ((eq? key 'editor) "1")
          (else #f)
    ) ;cond
  ) ;define
  (let ((res (pi-review-preview fs legacy-ui)))
    (check (map car res) => '(1))
    (check keys => '(preview select editor))
  ) ;let
) ;let*

(let ((ar-ui (lambda (key title value) #t)))
  (check (procedure? ar-ui) => #t)
) ;let

;; 关闭 dismiss/取消导致的 extension-ui-cancelled 不被当作 Esc 返回报告，直接结束预览
(let ((calls 0))
  (define (ui key title value . rest)
    (if (eq? key 'preview)
      (begin
        (set! calls (+ calls 1))
        (error 'extension-ui-cancelled "dismissed")
      ) ;begin
      #f
    ) ;if
  ) ;define
  (check (pi-review-preview fs ui) => #f)
  (check calls => 1)
) ;let

(check-report)
