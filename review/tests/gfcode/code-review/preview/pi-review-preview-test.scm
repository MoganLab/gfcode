;; pi-review-preview
;; 预览并按严重程度或自定义编号选择问题。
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
;; 带原编号的问题列表；取消、解析失败或无问题时为 #f。非法编号重试。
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

(define (choose answers)
  (define (ui key title value)
    (let ((answer (car answers)))
      (set! answers (cdr answers))
      (case key
       ((preview) (check-true (string-contains? (car value) "Code Review")))
       ((select
        ) ;select
        (check value
          =>
          '("修复 Critical (1)" "修复 Critical + High (2)"
            "修复所有问题 (7)" "自定义修复"
            "切换到 /review --auto 自动修复高优问题")
        ) ;check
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
(check (choose '(#t #f #f)) => #f)
(check (choose '(#t 3 #f #f #f)) => #f)
(check (choose '(#t 0)) => '(1))
(check (choose '(#t 1)) => '(1 2))
(check (choose '(#t 2)) => '(1 2 3 4 5 6 7))
(check (choose '(#t 3 "1,3,5-7")) => '(1 3 5 6 7))
(check (choose '(#t 3 "" " " "0" "8" "-2" "2-" "5-2" "1,2," "1,,2" "1-2-3" "1.0"
                 "1,9" "a" "3, 1-3, 1")
       ) ;choose
  =>
  '(1 2 3)
) ;check

(define (only-preview key title value)
  (check key => 'preview)
  #t
) ;define
(check (pi-review-preview '() only-preview) => #f)
(check (pi-review-preview (pi-parse-review-findings "bad") only-preview) => #f)

;; 人工修复选择菜单提供切换到 /review --auto 的入口：返回 (auto)，
;; 由交互层映射为自动高优选择，无需 Esc 退出预览。
(let ((res
        (let ((answers '(#t 4)))
          (define (ui key title value)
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
