;; review-fix-todo-compact-lines
;; 将 Fix 批次渲染为紧凑 Todo 行列表。
;;
;; 语法
;; ----
;; (review-fix-todo-compact-lines state width)
;;
;; 参数
;; ----
;; state : review-fix-state? 批次状态。width : integer? 渲染宽度。
;;
;; 返回值
;; ----
;; list of string，保留原编号并支持长列表折叠。
(import (liii check)
  (liii string)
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

(let ((lines (review-fix-todo-compact-lines (make-review-fix-state selected) 120)))
  (check (pair? lines) => #t)
  (let ((text (string-join lines "\n")))
    (check-true (string-contains? text "#1"))
    (check-true (string-contains? text "#3"))
    (check-true (string-contains? text "#5"))
    (check-true (string-contains? text "#7"))
    (check-false (string-contains? text "#2"))
  ) ;let
) ;let

(let ((many
        (map (lambda (id) (cons id (finding "LOW" "f" 1 "c" "msg")))
          '(1 2 3 4 5 6 7 8 9 10)
        ) ;map
      ) ;many
     ) ;
  (check-true
    (< (length (review-fix-todo-compact-lines (make-review-fix-state many) 120)) 10)
  ) ;check-true
) ;let

(check (review-fix-todo-compact-lines (make-review-fix-state '()) 120) => '())

(check-report)
