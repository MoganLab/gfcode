;; pi-guard-path
;; 路径形态预检：Windows 上 MSYS/POSIX 风格路径（/c/... /tmp/...）拦截
;;
;; 语法
;; ----
;; (pi-guard-path raw-path verb)
;;
;; 参数
;; ----
;; raw-path : string?，工具入参原样路径
;; verb : string?，工具动词（"read" / "edit" / "write"），用于报错文案定位
;;
;; 返回值
;; ------
;; 非 MSYS 风格路径（或非 Windows 平台）返回 #t 放行；
;; Windows 上以 / 开头的 MSYS 风格路径抛 error，消息复用 gfsh 的统一文案：
;; "gfsh: <verb>: MSYS-style path not supported: \"<target>\"; please use Windows style, e.g. \"<suggest>\""
;; （<suggest> 由 sh-msys-suggest 给出，如 /c/Users/x → C:/Users/x、/tmp/x → $TMP/x）。
;; 拦截在路径解析前进行，避免底层 path-resolve 把 /c/x 误解析为 C:\c\x 等错误位置。

(import (scheme base)
  (liii check)
  (liii path)
  (liii os)
  (liii pi code core tools fs-guard)
) ;import

(check-set-mode! 'report-failed)

(define (%error-msg thunk)
  (catch #t
    thunk
    (lambda (tag . info)
      (cond
       ((and (pair? info) (pair? (car info)) (string? (caar info))) (caar info))
       ((and (pair? info) (string? (car info))) (car info))
       (else "")
      ) ;cond
    ) ;lambda
  ) ;catch
) ;define

;; 正常 Windows 风格路径与相对路径：一律放行
(check-true (pi-guard-path "C:\\Users\\darcy\\x.txt" "read"))
(check-true (pi-guard-path "C:/Users/darcy/x.txt" "write"))
(check-true (pi-guard-path "relative/path.txt" "edit"))
(check-true (pi-guard-path "x.txt" "read"))

;; MSYS 风格路径拦截：仅 Windows 生效，非 Windows 平台放行
(when (os-windows?)
  ;; /c/... 盘符映射 → 抛错且文案含 C:/ 建议
  (check-catch 'error (pi-guard-path "/c/Users/darcy/x.txt" "read"))
  (check (%error-msg (lambda () (pi-guard-path "/c/Users/darcy/x.txt" "read")))
    =>
    "gfsh: read: MSYS-style path not supported: \"/c/Users/darcy/x.txt\"; please use Windows style, e.g. \"C:/Users/darcy/x.txt\""
  ) ;check

  ;; /tmp/... 挂载点 → 抛错且文案含 $TMP 建议
  (check-catch 'error (pi-guard-path "/tmp/x.log" "write"))
  (check (%error-msg (lambda () (pi-guard-path "/tmp/x.log" "write")))
    =>
    "gfsh: write: MSYS-style path not supported: \"/tmp/x.log\"; please use Windows style, e.g. \"$TMP/x.log\""
  ) ;check

  ;; verb 随工具变化（edit）
  (check-catch 'error (pi-guard-path "/c/x" "edit"))
  (check (%error-msg (lambda () (pi-guard-path "/c/x" "edit")))
    =>
    "gfsh: edit: MSYS-style path not supported: \"/c/x\"; please use Windows style, e.g. \"C:/x\""
  ) ;check

  ;; 其余 / 开头挂载点（无通用映射）也拦截，文案给"无对应 Windows 路径"提示
  (check-catch 'error (pi-guard-path "/usr/bin" "read"))
) ;when

(check-report)
