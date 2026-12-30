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
;; 带原编号的问题列表；选择「不修复，结束审阅」、取消预览、解析失败或无问题时为 #f。
;; 选择「不修复，结束审阅」后不重新打开报告预览；选择菜单取消（ui 返回 #f）时重新预览。
;; 非法自定义编号重试；选择菜单通过 ui 的额外 options 参数传入 ((escape . #f))。

(import (scheme base)
  (liii check)
  (liii string)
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
        (check rest => '(((escape . #f))))
        (check value => full-options)
       ) ;
       ((editor) (check value => ""))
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

(define (only-preview key title value)
  (check key => 'preview)
  #t
) ;define
(check (pi-review-preview '() only-preview) => #f)
(check (pi-review-preview (pi-parse-review-findings "bad") only-preview) => #f)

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

(check-report)
