;; make-review-fix-state
;; 从带原编号的问题列表创建 Review Fix 批次状态。
;;
;; 语法
;; ----
;; (make-review-fix-state selected)
;;
;; 参数
;; ----
;; selected : list
;; 形如 ((编号 . finding) ...) 的列表；编号须为正整数，finding 须为
;; pi-review-finding?。空列表创建空批次。
;;
;; 返回值
;; ----
;; review-fix-state?
;; 初始状态全部为 pending 的新批次。保留输入顺序与编号，不重新编号；
;; 参数非列表抛 type-error，编号非正整数抛 value-error，finding 类型错误抛 type-error。

(import (scheme base)
  (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review parse)
  (gfcode view todo-item)
) ;import
(check-set-mode! 'report-failed)

(define f1
  (make-pi-review-finding "HIGH" "session.scm" 128 "restore"
    "修复会话恢复" "加测试"
  ) ;make-pi-review-finding
) ;define

(define f3
  (make-pi-review-finding "CRITICAL" "worker.scm" 246 "crash"
    "处理异常退出" #f
  ) ;make-pi-review-finding
) ;define

(define st (make-review-fix-state (list (cons 5 f1) (cons 1 f3))))
(check-true (review-fix-state? st))
(check (review-fix-state-total st) => 2)
(check (review-fix-state-fixed-count st) => 0)
(check (map review-fix-entry-id (review-fix-state-items st)) => '(5 1))
(check
  (map (lambda (e) (todo-item-status (review-fix-entry-todo e)))
    (review-fix-state-items st)
  ) ;map
  =>
  '(pending pending)
) ;check
(check
  (eq? (review-fix-entry-finding (car (review-fix-state-items st))) f1)
  =>
  #t
) ;check

(check (todo-item-id (review-fix-entry-todo (review-fix-state-ref st 5))) => 5)
(check (todo-item-title (review-fix-entry-todo (review-fix-state-ref st 5)))
  =>
  "restore"
) ;check
(check (todo-item-severity (review-fix-entry-todo (review-fix-state-ref st 5)))
  =>
  "High"
) ;check
(check (todo-item-location (review-fix-entry-todo (review-fix-state-ref st 5)))
  =>
  "session.scm:128"
) ;check
(check (todo-item-description (review-fix-entry-todo (review-fix-state-ref st 5)))
  =>
  "修复会话恢复"
) ;check

(let ((crit (review-fix-entry-todo (review-fix-state-ref st 1))))
  (check (todo-item-severity crit) => "Critical")
  (check (todo-item-location crit) => "worker.scm:246")
) ;let

(let ((t
        (review-fix-entry-todo
          (review-fix-state-ref
            (make-review-fix-state (list (cons 9 (make-pi-review-finding "MEDIUM" "a.scm" #f "style" "缺失行号" #f))
                                   ) ;list
            ) ;make-review-fix-state
            9
          ) ;review-fix-state-ref
        ) ;review-fix-entry-todo
      ) ;t
     ) ;
  (check (todo-item-location t) => "a.scm")
  (check (todo-item-severity t) => "Medium")
  (check (todo-item-title t) => "style")
) ;let

(let ((t
        (review-fix-entry-todo
          (review-fix-state-ref
            (make-review-fix-state (list (cons 2
                                           (make-pi-review-finding "INFO" "b.scm" 3 "   " "空白类别回退到描述" #f)
                                         ) ;cons
                                   ) ;list
            ) ;make-review-fix-state
            2
          ) ;review-fix-state-ref
        ) ;review-fix-entry-todo
      ) ;t
     ) ;
  (check (todo-item-title t) => "空白类别回退到描述")
  (check (todo-item-severity t) => "Info")
) ;let

(let ((t
        (review-fix-entry-todo
          (review-fix-state-ref
            (make-review-fix-state (list (cons 4 (make-pi-review-finding "OTHER" "" #f " " "   " #f)))
            ) ;make-review-fix-state
            4
          ) ;review-fix-state-ref
        ) ;review-fix-entry-todo
      ) ;t
     ) ;
  (check (todo-item-title t) => "Code Review")
  (check (todo-item-severity t) => #f)
  (check (todo-item-location t) => #f)
  (check (todo-item-description t) => "   ")
) ;let

(let ((t
        (review-fix-entry-todo
          (review-fix-state-ref
            (make-review-fix-state (list (cons 6 (make-pi-review-finding "INFO" "a" #f "t" "长描述" "s")))
            ) ;make-review-fix-state
            6
          ) ;review-fix-state-ref
        ) ;review-fix-entry-todo
      ) ;t
     ) ;
  (check (todo-item-description t) => "长描述")
) ;let

(check-true (review-fix-state? (make-review-fix-state '())))
(check (review-fix-state-total (make-review-fix-state '())) => 0)
(check (review-fix-state-items (make-review-fix-state '())) => '())

(check-catch 'type-error (make-review-fix-state #f))
(check-catch 'value-error (make-review-fix-state (list (cons 0 f1))))
(check-catch 'value-error (make-review-fix-state (list (cons -1 f1))))
(check-catch 'value-error (make-review-fix-state (list (cons "1" f1))))
(check-catch 'type-error (make-review-fix-state (list (cons 1 "not-finding"))))

(check-report)
