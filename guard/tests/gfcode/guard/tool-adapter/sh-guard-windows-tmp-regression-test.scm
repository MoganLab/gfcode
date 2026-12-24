;; sh-guard-windows-tmp-regression
;; 回归：原始场景权限判断（/tmp 重定向不再误报 outside-workspace）。
;;
;; 语法
;; ----
;; (sh-guard-check-bash command cwd policy)
;;
;; 参数
;; ----
;; command : string?
;; cwd : string?
;; policy : sh-guard-policy?
;;
;; 返回值
;; ------
;; sh-guard-decision?

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii gfsh state)
  (gfcode guard config)
  (gfcode guard tool-adapter)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define policy (sh-guard-load-policy "."))

(define ws (getcwd))

(define (eff cmd)
  (sh-guard-decision-effect (sh-guard-check-bash cmd ws policy))
) ;define

;; /tmp 重定向：Windows 下规范化为真实临时目录，命中 allow.bash.tmpdir 放行；
;; 非 Windows 下 /tmp 即系统临时目录，同样放行。
(check (eff "echo hi > /tmp/x.txt") => 'allow)
;; /c/Windows 绝对路径在工作区外：被 outside-workspace 拦截。
(check (eff "echo hi > /c/Windows/x.txt") => 'block)
;; /dev/null 不产生写目标：放行。
(check (eff "echo hi > /dev/null") => 'allow)

(check-report)
