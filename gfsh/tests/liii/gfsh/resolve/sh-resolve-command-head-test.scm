;; sh-resolve-command-head
;; 解析命令头，仅 Windows 上对裸名 find/find.exe 拦截并指向 GNU find。
;;
;; 语法
;; ----
;; (sh-resolve-command-head head [resolve-fn])
;;
;; 参数
;; ----
;; head : string?
;; 命令头（经 symbol->string 转换后的字符串）。
;; resolve-fn : procedure?（可选，默认 sh-lookup-find-path）
;; 解析函数，注入便于测试落空抛错。
;;
;; 返回值
;; ----
;; string?
;; 非 Windows 或非 find 头原样返回 head；Windows 裸名 find 命中候选后
;; 返回 GNU find 绝对路径，落空抛 environment-error（含安装指引）。

(import (scheme base)
  (scheme char)
  (liii check)
  (liii os)
  (liii path)
  (liii string)
  (liii shutil)
  (liii subprocess)
  (liii gfsh resolve)
) ;import

(check-set-mode! 'report-failed)

(when (os-windows?)
  ;; 非 find 头原样返回（含显式全路径，尊重调用者意图）
  (check (sh-resolve-command-head "ls") => "ls")
  (check (sh-resolve-command-head "C:\\Windows\\System32\\find.exe")
    =>
    "C:\\Windows\\System32\\find.exe"
  ) ;check

  ;; 落空时抛 environment-error（注入恒返回 #f 的解析器）
  (check-catch 'environment-error
    (begin
      (run-set! 'find #f)
      (sh-resolve-command-head "find" (lambda () #f))
    ) ;begin
  ) ;check-catch

  ;; 命中后缓存：再次调用返回同一字符串，不再探测
  (run-set! 'find #f)
  (let ((r (sh-resolve-command-head "find")))
    (check-true (and (string? r) (string-contains? r "find.exe")))
    (check (sh-resolve-command-head "find") => r)
  ) ;let
) ;when

;; 非 Windows：完全放行，不拦截、不探测
(when (not (os-windows?))
  (check (sh-resolve-command-head "find") => "find")
  (check (sh-resolve-command-head "find.exe") => "find.exe")
) ;when

(check-report)
