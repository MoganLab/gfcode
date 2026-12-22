;; make-todo-item
;; 构造一个不可变的待办展示记录，集中校验必填字段与可选元数据。
;;
;; 语法
;; ----
;; (make-todo-item id title status [severity] [location] [description])
;;
;; 参数
;; ----
;; id : 正整数
;; 业务层原始编号，不要求连续或从 1 开始。
;;
;; title : 非空字符串
;; 紧凑标题，可包含中文及空白，首尾空白外的字符完整保存。
;;
;; status : 符号
;; 业务层明确给出的状态，取值限于 pending、in-progress、done、skipped、
;; failed、unconfirmed 之一。
;;
;; severity : string | #f，可选，默认 #f
;; 已格式化的严重程度展示字符串。
;;
;; location : string | #f，可选，默认 #f
;; 已格式化的位置展示字符串，如 "worker.scm:246"。
;;
;; description : string | #f，可选，默认 #f
;; 完整问题描述或补充说明，展示时按需截断或折行。
;;
;; 返回值
;; ----
;; todo-item?
;; 新建的待办记录。完整字段和最小字段构造均保存原始输入，不截断、不重编号、
;; 不转换大小写。可选字段缺省时为 #f。

(import (scheme base) (liii check) (gfcode view todo-item))
(check-set-mode! 'report-failed)

(let ((t (make-todo-item 3
           "处理异常退出"
           'in-progress
           "High"
           "worker.scm:246"
           "完整问题描述"
         ) ;make-todo-item
      ) ;t
     ) ;
  (check-true (todo-item? t))
  (check (todo-item-id t) => 3)
  (check (todo-item-title t) => "处理异常退出")
  (check (todo-item-status t) => 'in-progress)
  (check (todo-item-severity t) => "High")
  (check (todo-item-location t) => "worker.scm:246")
  (check (todo-item-description t) => "完整问题描述")
) ;let

(let ((t (make-todo-item 1 "A" 'pending)))
  (check (todo-item-severity t) => #f)
  (check (todo-item-location t) => #f)
  (check (todo-item-description t) => #f)
) ;let

;; 非连续编号原样保留
(let ((t (make-todo-item 10 "第 10 项" 'pending)))
  (check (todo-item-id t) => 10)
  (check (todo-item-title t) => "第 10 项")
) ;let

;; title 保留内部空白与首尾空白（仅用于空标题判定）
(let ((t (make-todo-item 1 " 保留前后空格 " 'pending)))
  (check (todo-item-title t) => " 保留前后空格 ")
) ;let

;; 仅提供部分可选字段：severity 给出，location 与 description 仍为 #f
(let ((t (make-todo-item 1 "A" 'done "Critical")))
  (check (todo-item-severity t) => "Critical")
  (check (todo-item-location t) => #f)
  (check (todo-item-description t) => #f)
) ;let

(check-catch 'type-error (make-todo-item 0 "A" 'pending))
(check-catch 'type-error (make-todo-item -3 "A" 'pending))
(check-catch 'type-error (make-todo-item 'one "A" 'pending))
(check-catch 'type-error (make-todo-item 1.5 "A" 'pending))
(check-catch 'type-error (make-todo-item 1 'sym 'pending))
(check-catch 'type-error (make-todo-item 1 "A" "pending"))
(check-catch 'type-error (make-todo-item 1 "A" #f))
(check-catch 'value-error (make-todo-item 1 "" 'pending))
(check-catch 'value-error (make-todo-item 1 "   " 'pending))
(check-catch 'value-error (make-todo-item 1 "A" 'unknown))
(check-catch 'type-error (make-todo-item 1 "A" 'pending 'sev))
(check-catch 'type-error (make-todo-item 1 "A" 'pending "High" 'loc))
(check-catch 'type-error (make-todo-item 1 "A" 'pending "High" "f:1" 'desc))

(check-report)
