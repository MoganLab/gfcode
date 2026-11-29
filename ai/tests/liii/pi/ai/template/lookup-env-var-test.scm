;; lookup-env-var
;; 从自定义环境或进程环境变量中查找变量值。
;;
;; 语法
;; ----
;; (lookup-env-var name)
;; (lookup-env-var name custom-env)
;;
;; 参数
;; ----
;; name : string?
;; 环境变量名。
;;
;; custom-env : alist? 或 #f
;; 自定义环境变量关联表，形如 (list (cons "NAME" "value"))；缺省 #f 时读当前进程环境。
;; 空表 () 视为空自定义环境，所有变量均未找到。
;;
;; 返回值
;; ----
;; string? 或 #f
;; 环境变量值，未找到时返回 #f。
;; custom-env 非 #f 且不是合法 alist 时抛 type-error；
;; 命中项的值不是 string 时抛 value-error。

(import (liii check) (liii pi ai template) (scheme process-context))

(check-set-mode! 'report-failed)

(let ((env (list (cons "MY_KEY" "my_val"))))
  (check (lookup-env-var "MY_KEY" env) => "my_val")
  (check (lookup-env-var "NOT_EXIST" env) => #f)
  (check (lookup-env-var "NOT_EXIST" '()) => #f)
) ;let

;; 缺省 custom-env：读进程环境（结果取决于运行环境，仅验证返回类型与进程环境一致）
(check (lookup-env-var "MY_KEY" #f) => (get-environment-variable "MY_KEY"))

;; 非 string 值：抛 value-error
(check-catch 'value-error (lookup-env-var "A" (list (cons "A" 42))))
;; 非 alist 入参：抛 type-error
(check-catch 'type-error (lookup-env-var "A" 42))
(check-catch 'type-error (lookup-env-var "A" '((a . 1) bad)))

(check-report)
