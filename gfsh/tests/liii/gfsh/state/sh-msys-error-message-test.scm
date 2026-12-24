;; sh-msys-error-message
;; MSYS 风格路径拦截的统一报错文案：内建 cd 与重定向目标共用，仅 ctx
;; （如 "cd"、"redirect target"）随调用点变化。调用方各自决定错误机制
;; （内建用 sh-error-display + 返回码，重定向用 error 抛异常）。
;;
;; 语法
;; ----
;; (sh-msys-error-message ctx target)
;;
;; 参数
;; ----
;; ctx : string?，调用点上下文标签（如 "cd"、"redirect target"）
;; target : string?，MSYS 风格路径字符串（以 / 开头）
;;
;; 返回值
;; -----
;; string?，统一格式文案：
;; "gfsh: <ctx>: MSYS-style path not supported: \"<target>\""
;; 错误行仅说明原因；可直接执行的改写命令由 sh-msys-rewrite-command 生成，
;; 顶层 guard 经 sh-msys-error-target 提取 target 后单独拼接（见各自测试）。

(import (scheme base) (liii check) (liii gfsh state))

(check-set-mode! 'report-failed)

;; ctx 随调用点变化，文案结构固定
(check (sh-msys-error-message "cd" "/c/Users/darcy")
  =>
  "gfsh: cd: MSYS-style path not supported: \"/c/Users/darcy\""
) ;check
(check (sh-msys-error-message "redirect target" "/tmp/x.log")
  =>
  "gfsh: redirect target: MSYS-style path not supported: \"/tmp/x.log\""
) ;check
(check (sh-msys-error-message "read" "/c/x")
  =>
  "gfsh: read: MSYS-style path not supported: \"/c/x\""
) ;check

;; 无通用映射的挂载点也保持相同的简洁错误格式
(check (sh-msys-error-message "edit" "/usr/bin")
  =>
  "gfsh: edit: MSYS-style path not supported: \"/usr/bin\""
) ;check

(check-report)
