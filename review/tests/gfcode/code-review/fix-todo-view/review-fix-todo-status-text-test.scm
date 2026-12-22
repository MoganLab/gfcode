;; review-fix-todo-status-text
;; 生成 Fix 状态栏文本。
;;
;; 语法
;; ----
;; (review-fix-todo-status-text state)
;;
;; 参数
;; ----
;; state : review-fix-state?
;;
;; 返回值
;; ----
;; string，形如 🔧 Fix n/total，只统计 FIXED。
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

(let ((st (make-review-fix-state selected)))
  (check (review-fix-todo-status-text st) => "🔧 Fix 0/4")
  (let* ((s1 (review-fix-state-apply-text st "[FIX:1:FIXED]"))
         (s2 (review-fix-state-apply-text s1 "[FIX:3:SKIPPED]"))
         (s3 (review-fix-state-apply-text s2 "[FIX:5:FAILED]"))
        ) ;
    (check (review-fix-todo-status-text s1) => "🔧 Fix 1/4")
    (check (review-fix-todo-status-text s3) => "🔧 Fix 1/4")
  ) ;let*
) ;let

(check-report)
