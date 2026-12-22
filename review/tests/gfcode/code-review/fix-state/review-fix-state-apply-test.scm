;; review-fix-state-apply
;; 将一条解析出的 Fix 进度应用到批次状态。
;;
;; 语法
;; ----
;; (review-fix-state-apply state progress)
;;
;; 参数
;; ----
;; state : review-fix-state?
;; 当前批次状态（非该类型抛 type-error）。
;;
;; progress : review-fix-progress?
;; 一条进度记录（非该类型抛 type-error）。
;;
;; 返回值
;; ----
;; review-fix-state?
;; 新的批次状态，不修改原 state。规则：
;; - START：目标为 pending 或 in-progress 时变为 in-progress，并把其他
;;   in-progress 项退回 pending；目标已为终态时忽略。
;; - FIXED / SKIPPED / FAILED：直接把目标置为 done / skipped / failed，
;;   不要求先出现 START，可覆盖此前终态（最后一个明确标记生效）。
;; - 未知编号、非正整数或非法动作返回原状态。

(import (scheme base)
  (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review parse)
  (gfcode view todo-item)
) ;import
(check-set-mode! 'report-failed)

(define (f m)
  (make-pi-review-finding "HIGH" "a.scm" 1 "bug" m #f)
) ;define

(define s0
  (make-review-fix-state (list (cons 1 (f "one")) (cons 3 (f "three")) (cons 7 (f "seven")))
  ) ;make-review-fix-state
) ;define

(define (status-of st id)
  (todo-item-status (review-fix-entry-todo (review-fix-state-ref st id)))
) ;define

(define s1
  (review-fix-state-apply s0 (car (review-fix-parse-progress "[FIX:3:START]")))
) ;define
(check (status-of s1 1) => 'pending)
(check (status-of s1 3) => 'in-progress)
(check (status-of s0 3) => 'pending)

(define s2
  (review-fix-state-apply s1 (car (review-fix-parse-progress "[FIX:1:START]")))
) ;define
(check (status-of s2 1) => 'in-progress)
(check (status-of s2 3) => 'pending)

(define s3
  (review-fix-state-apply s2 (car (review-fix-parse-progress "[FIX:1:FIXED]")))
) ;define
(check (status-of s3 1) => 'done)
(check (review-fix-state-fixed-count s3) => 1)

(define s4
  (review-fix-state-apply s3 (car (review-fix-parse-progress "[FIX:1:START]")))
) ;define
(check (status-of s4 1) => 'done)

(define s5
  (review-fix-state-apply s4 (car (review-fix-parse-progress "[FIX:7:SKIPPED]")))
) ;define
(check (status-of s5 7) => 'skipped)
(check (review-fix-state-fixed-count s5) => 1)

(define s6
  (review-fix-state-apply s5 (car (review-fix-parse-progress "[FIX:3:FAILED]")))
) ;define
(check (status-of s6 3) => 'failed)
(check (review-fix-state-fixed-count s6) => 1)

(define unknown (car (review-fix-parse-progress "[FIX:99:FIXED]")))
(check (eq? (review-fix-state-apply s6 unknown) s6) => #t)

(check-catch 'type-error
  (review-fix-state-apply '() (car (review-fix-parse-progress "[FIX:1:FIXED]")))
) ;check-catch
(check-catch 'type-error (review-fix-state-apply s0 'bad))

(check-report)
