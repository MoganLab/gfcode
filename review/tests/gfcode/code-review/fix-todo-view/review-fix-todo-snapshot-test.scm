;; review-fix-todo-snapshot
;; 将 Fix 批次转换为 todos-snapshot 结构化快照。
;;
;; 语法
;; ----
;; (review-fix-todo-snapshot state)
;;
;; 参数
;; ----
;; state : review-fix-state?
;;
;; 返回值
;; ----
;; list of alist，每项含 id/title/status/severity/location/description，保留完整描述。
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
  (list (cons 1
          (finding "CRITICAL" "a.scm" 10 "crash" "First long problem description")
        ) ;cons
    (cons 3 (finding "HIGH" "b.scm" 20 "bug" "Third problem description"))
    (cons 5 (finding "HIGH" "c.scm" #f "perf" "Fifth problem description"))
    (cons 7 (finding "INFO" "d.scm" 30 "style" "Seventh problem description"))
  ) ;list
) ;define

(let ((snap (review-fix-todo-snapshot (make-review-fix-state selected))))
  (check
    (map (lambda (e) (cdr (assq 'id e))) snap)
    =>
    '(1 3 5 7)
  ) ;check
  (check (cdr (assq 'description (car snap))) => "First long problem description")
  (check (cdr (assq 'severity (car snap))) => "Critical")
  (check (cdr (assq 'location (car snap))) => "a.scm:10")
  (check (cdr (assq 'location (caddr snap))) => "c.scm")
  (check (cdr (assq 'status (car snap))) => 'pending)
) ;let

(check (review-fix-todo-snapshot (make-review-fix-state '())) => '())

(check-report)
