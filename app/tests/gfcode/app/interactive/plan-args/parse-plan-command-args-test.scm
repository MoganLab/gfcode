;; parse-plan-command-args
;; /plan 命令参数的严格解析：只接受空参数、--auto、--quit、--do 三个独立选项。
;;
;; 语法
;; ----
;; (parse-plan-command-args text)
;;
;; 参数
;; ----
;; text : string?
;; /plan 命令名后的原始参数文本。
;;
;; 返回值
;; ------
;; (values quit? auto? do? error)。
;; 合法输入 error 为 #f；非法时 error 为用法说明字符串，其余值为 #f。
;; 调用方必须在产生任何副作用前依据 error 拒绝并提示用法。
;; plan-command-arg-error? 判断 error 是否为非空错误说明。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii string)
  (gfcode app interactive plan-args)
) ;import
(check-set-mode! 'report-failed)

;; 空参数：无动作标志
(let-values (((quit? auto? do? error) (parse-plan-command-args "")))
  (check quit? => #f)
  (check auto? => #f)
  (check do? => #f)
  (check error => #f)
  (check (plan-command-arg-error? error) => #f)
) ;let-values

;; 仅空白：等同空参数
(let-values (((quit? auto? do? error) (parse-plan-command-args "   ")))
  (check quit? => #f)
  (check auto? => #f)
  (check do? => #f)
  (check error => #f)
) ;let-values

;; --auto
(let-values (((quit? auto? do? error) (parse-plan-command-args "--auto")))
  (check quit? => #f)
  (check auto? => #t)
  (check do? => #f)
  (check error => #f)
) ;let-values

;; --quit
(let-values (((quit? auto? do? error) (parse-plan-command-args "--quit")))
  (check quit? => #t)
  (check auto? => #f)
  (check do? => #f)
  (check error => #f)
) ;let-values

;; --do
(let-values (((quit? auto? do? error) (parse-plan-command-args "--do")))
  (check quit? => #f)
  (check auto? => #f)
  (check do? => #t)
  (check error => #f)
) ;let-values

;; 附加正文：报错，所有标志为 #f
(let-values (((quit? auto? do? error) (parse-plan-command-args "更多消息")))
  (check quit? => #f)
  (check auto? => #f)
  (check do? => #f)
  (check-true (plan-command-arg-error? error))
  (check-true (string-contains? error "Unknown /plan argument"))
  (check-true (string-contains? error "更多消息"))
) ;let-values

;; --auto 带尾随正文：报错
(let-values (((quit? auto? do? error) (parse-plan-command-args "--auto 更多消息")))
  (check quit? => #f)
  (check auto? => #f)
  (check do? => #f)
  (check-true (plan-command-arg-error? error))
) ;let-values

;; 未知选项：报错
(let-values (((quit? auto? do? error) (parse-plan-command-args "--unknown")))
  (check-true (plan-command-arg-error? error))
) ;let-values

;; 组合选项 --auto --quit：报错（不允许多个）
(let-values (((quit? auto? do? error) (parse-plan-command-args "--auto --quit")))
  (check-true (plan-command-arg-error? error))
) ;let-values

;; plan-command-arg-error? 对 #f 与空串返回 #f
(check (plan-command-arg-error? #f) => #f)
(check (plan-command-arg-error? "") => #f)

(check-report)
