;; sh-while 执行层报错
;; while 循环在解析阶段产出 (sh-while cond body) 节点（避免 guard 整条
;; 拦截含 while 的命令），但 gfsh 执行层不支持 while：sh-stem-eval 遇到
;; sh-while 时明确抛 value-error 告知用户改用 for，而非静默跳过或崩溃。
;;
;; 语法
;; ----
;; (sh-stem-eval '(sh-while cond body))
;;
;; 参数
;; ----
;; cond : pair?
;; 循环条件 sh-stem 节点。
;; body : pair?
;; 循环体 sh-stem 节点。
;;
;; 返回值
;; -----
;; 不返回：抛 'value-error，消息提示使用 for 循环。

(import (scheme base)
  (scheme read)
  (liii check)
  (liii gfsh eval)
) ;import
(check-set-mode! 'report-failed)

;; 执行层不支持 while：抛 value-error 而非静默跳过或崩溃
(check-catch 'value-error (sh-stem-eval '(sh-while (true) (echo "1"))))
(check-catch 'value-error
  (sh-stem-eval '(sh-while (read "line") (echo (sh-ref "line"))))
) ;check-catch

;; 报错消息明确告知用户改用 for 循环语法
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (sh-stem-eval '(sh-while (true) (echo "1")))
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg
    =>
    "gfsh: 'while' loop is not supported, please use 'for' loop syntax"
  ) ;check
) ;let

(check-report)
