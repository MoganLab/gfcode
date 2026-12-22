;; pi-review-auto-selection
;; 从审查问题中选择自动修复的 Critical 与 High 问题。
;;
;; 语法
;; ----
;; (pi-review-auto-selection findings)
;;
;; 参数
;; ----
;; findings : list?
;; 审查解析出的问题列表。
;;
;; 返回值
;; ----
;; list? | #f
;; 保留排序后原编号的 CRITICAL/HIGH 配对列表；无可修复问题或含 parse-error 时为 #f。

(import (liii check) (gfcode code-review auto-fix) (gfcode code-review parse))

(check-set-mode! 'report-failed)

(let* ((fs (list (make-pi-review-finding "INFO" "i" 1 "style" "info")
             (make-pi-review-finding "HIGH" "h" 2 "bug" "high")
             (make-pi-review-finding "MEDIUM" "m" 3 "style" "med")
             (make-pi-review-finding "CRITICAL" "c" 4 "sec" "crit")
           ) ;list
       ) ;fs
       (items (pi-review-auto-selection fs))
      ) ;
  (check (map car items) => '(1 2))
  (check
    (map (lambda (x) (pi-review-finding-severity (cdr x))) items)
    =>
    '("CRITICAL" "HIGH")
  ) ;check
) ;let*

(check (pi-review-auto-selection '()) => #f)
(check (pi-review-auto-selection (list (make-pi-review-finding "MEDIUM" "a" 1 "style" "m")
                                   (make-pi-review-finding "INFO" "b" 2 "style" "i")
                                 ) ;list
       ) ;pi-review-auto-selection
  =>
  #f
) ;check
(check (pi-review-auto-selection (pi-parse-review-findings "not json")) => #f)

(check-report)
