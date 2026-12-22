;; review-fix-todo-summary
;; 生成 Fix 批次结算摘要。
;;
;; 语法
;; ----
;; (review-fix-todo-summary state)
;;
;; 参数
;; ----
;; state : review-fix-state?
;;
;; 返回值
;; ----
;; string，列出 fixed/skipped/failed/unconfirmed 数量；仅 done 计入 fixed。
(import (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review fix-todo-view)
  (gfcode code-review parse)
) ;import
(check-set-mode! 'report-failed)

(define (finding sev file line cat msg)
  (make-pi-review-finding sev file line cat msg #f)
) ;define

(define selected
  (list (cons 1 (finding "CRITICAL" "a.scm" 10 "crash" "First"))
    (cons 3 (finding "HIGH" "b.scm" 20 "bug" "Third"))
    (cons 5 (finding "HIGH" "c.scm" #f "perf" "Fifth"))
    (cons 7 (finding "INFO" "d.scm" 30 "style" "Seventh"))
  ) ;list
) ;define

(let* ((st (make-review-fix-state selected))
       (s1 (review-fix-state-apply-text st "[FIX:1:FIXED] [FIX:3:SKIPPED] [FIX:5:FAILED]")
       ) ;s1
       (settled (review-fix-state-finish s1))
      ) ;
  (check (review-fix-todo-summary settled)
    =>
    "Fix finished: 1/4 fixed, 1 skipped, 1 failed, 1 unconfirmed."
  ) ;check
) ;let*

(check (review-fix-todo-summary (review-fix-state-finish (make-review-fix-state '())))
  =>
  "Fix finished: 0/0 fixed, 0 skipped, 0 failed, 0 unconfirmed."
) ;check

(check-report)
