;; todo-item-description
;; 读取待办记录的完整问题描述或补充说明。
;;
;; 语法
;; ----
;; (todo-item-description item)
;;
;; 参数
;; ----
;; item : todo-item?
;; 待办记录。
;;
;; 返回值
;; ----
;; string | #f
;; 构造时传入的完整描述，原样保存，不截断；未提供时为 #f。

(import (scheme base) (liii check) (gfcode view todo-item))
(check-set-mode! 'report-failed)

(check (todo-item-description (make-todo-item 1
                                "A"
                                'pending
                                "High"
                                "f.scm"
                                "完整问题描述"))
  =>
  "完整问题描述"
) ;check
(check (todo-item-description (make-todo-item 1
                                "A"
                                'pending
                                "High"
                                "f.scm"
                                "多段\n描述保留换行"))
  =>
  "多段\n描述保留换行"
) ;check
(check (todo-item-description (make-todo-item 1 "A" 'pending)) => #f)
(check (todo-item-description (make-todo-item 1 "A" 'pending "High" "f.scm" #f))
  =>
  #f
) ;check

(check-report)
