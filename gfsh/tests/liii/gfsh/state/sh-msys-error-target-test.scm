;; sh-msys-error-target
;; 从 MSYS 报错文案中提取被拦截的目标路径。文案格式固定为
;; "...MSYS-style path not supported: \"<target>\"; ..."，提取引号内的 target。
;; 供顶层 guard 在无法直接拿到 target 时使用（s7 symbol-first error 不携带
;; 可达 irritants）。
;;
;; 语法
;; ----
;; (sh-msys-error-target msg)
;;
;; 参数
;; ----
;; msg : any
;; MSYS 报错文案（通常为 error-object 的 message 字符串）。
;;
;; 返回值
;; -----
;; string? 或 #f
;; 成功提取时返回引号内的 target 路径字符串；文案不含固定前缀、target
;; 后无 "; 结尾、或 msg 非字符串时返回 #f。

(import (scheme base) (liii check) (liii gfsh state))

(check-set-mode! 'report-failed)

;; 标准 redirect 文案：提取引号内 target
(check (sh-msys-error-target "gfsh: redirect target: MSYS-style path not supported: \"/tmp/test.txt\"; please use Windows style, e.g. \"$TMP/test.txt\""
       ) ;sh-msys-error-target
  =>
  "/tmp/test.txt"
) ;check

;; cd 文案同样可提取
(check (sh-msys-error-target "gfsh: cd: MSYS-style path not supported: \"/c/Users/darcy\"; please use Windows style, e.g. \"C:/Users/darcy\""
       ) ;sh-msys-error-target
  =>
  "/c/Users/darcy"
) ;check

;; 盘符路径 target
(check (sh-msys-error-target "gfsh: read: MSYS-style path not supported: \"/c/x\"; please use Windows style"
       ) ;sh-msys-error-target
  =>
  "/c/x"
) ;check

;; 文案不含前缀 → #f
(check-false (sh-msys-error-target "some other error message"))
;; 非字符串 → #f
(check-false (sh-msys-error-target 42))
(check-false (sh-msys-error-target 'symbol))

(check-report)
