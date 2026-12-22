;; todo-item-title
;; 读取待办记录的紧凑标题，原样保存构造时传入的字符串。
;;
;; 语法
;; ----
;; (todo-item-title item)
;;
;; 参数
;; ----
;; item : todo-item?
;; 待办记录。
;;
;; 返回值
;; ----
;; string
;; 构造时传入的标题，不截断、不去除内部空白。

(import (scheme base) (liii check) (gfcode view todo-item))
(check-set-mode! 'report-failed)

(check (todo-item-title (make-todo-item 1 "修复会话恢复" 'pending))
  =>
  "修复会话恢复"
) ;check
(check (todo-item-title (make-todo-item 1 " 保留前后空格 " 'pending))
  =>
  " 保留前后空格 "
) ;check
(check (todo-item-title (make-todo-item 1 "处理 worker 异常退出" 'pending))
  =>
  "处理 worker 异常退出"
) ;check

(check-report)
