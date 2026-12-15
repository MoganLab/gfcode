;; sh-case 执行层报错
;; case 在解析阶段产出 (sh-case word clause ...) 节点（避免 guard 整条
;; 拦截含 case 的命令），但 gfsh 执行层不支持 case：sh-stem-eval 遇到
;; sh-case 时明确抛 value-error 告知用户改用 if，而非静默跳过或崩溃。
;;
;; 语法
;; ----
;; (sh-stem-eval '(sh-case word clause ...))
;;
;; 参数
;; ----
;; word : string? 或 pair?
;; 待匹配的词（字面量或 sh-ref 等动态词节点）。
;; clause : pair?
;; 分支节点，形如 ((sh-list pat ...) body)。
;;
;; 返回值
;; -----
;; 不返回：抛 'value-error，消息提示 gfsh 不支持 case 语法。

(import (scheme base) (scheme read) (liii check) (liii gfsh eval))
(check-set-mode! 'report-failed)

;; 执行层不支持 case：抛 value-error 而非静默跳过或崩溃
(check-catch 'value-error
  (sh-stem-eval '(sh-case (sh-ref "x") ((sh-list "a") (echo "A"))))
) ;check-catch
(check-catch 'value-error
  (sh-stem-eval '(sh-case "hello"
                   ((sh-list "*.scm") (echo "scheme"))
                   ((sh-list "*") (echo "other")))
  ) ;sh-stem-eval
) ;check-catch

;; 报错消息明确告知用户 gfsh 不支持 case 语法
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (sh-stem-eval '(sh-case (sh-ref "x") ((sh-list "a") (echo "A"))))
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg => "gfsh: 'case' syntax is not supported, please use 'if' syntax")
) ;let

(check-report)
