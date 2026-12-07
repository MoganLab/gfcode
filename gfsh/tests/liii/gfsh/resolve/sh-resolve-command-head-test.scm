;; sh-resolve-command-head
;; 解析命令头：Windows 上裸名命令经 PATH+PATHEXT 解析为绝对路径，
;; find 仍特殊拦截指向 GNU find。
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
;; 仅 find 分支使用的解析函数，注入便于测试落空抛错。
;;
;; 返回值
;; ----
;; string?
;; 非 Windows 原样返回 head；Windows 上 find 裸名命中后返回 GNU find
;; 绝对路径，落空抛 environment-error（含安装指引）；Windows 上其它
;; 裸名命令经 PATH+PATHEXT 解析（跳过同名无扩展名 sh 脚本）命中后
;; 返回绝对路径，落空原样返回 head；显式全路径原样返回。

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
  ;; 裸名命令解析为 PATH+PATHEXT 命中的绝对路径（跳过同名无扩展名
  ;; sh 脚本，优先 .cmd/.exe 等可执行后缀）。ls 命中 ls.exe，断言
  ;; 返回含 ls 的绝对路径而非原样裸名。
  (check-true
    (let ((r (sh-resolve-command-head "ls")))
      (and (string? r) (string-contains? r "ls") (string-contains? r ".exe"))
    ) ;let
  ) ;check-true
  ;; 显式全路径原样返回（尊重调用者意图，不拦截）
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
