;; resolve-path-string
;; 将路径字符串规范为绝对路径；绝对路径直接 resolve，相对路径按当前 cwd 拼接。
;; cwd 不可定时返回 unknown-write-target。
;;
;; 语法
;; ----
;; (resolve-path-string s ctx)
;;
;; 参数
;; ----
;; s : string?
;; 路径字符串。
;; ctx : 上下文向量
;;
;; 返回值
;; ----
;; string? 或 symbol?
;; 绝对路径字符串；cwd 未知时返回 unknown-write-target。

(import (scheme base) (liii check) (liii path) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define ctx (make-ctx "/ws"))

;; 绝对路径 resolve 后仍是绝对路径，basename 不变。
(check (path-name (path (resolve-path-string "/etc/a.txt" ctx))) => "a.txt")
;; 相对路径按 cwd 解析，父目录 basename 为 ws。
(check
  (path-name (path-parent (path (resolve-path-string "a.txt" ctx))))
  =>
  "ws"
) ;check
;; cwd 未知时返回 unknown-write-target。
(ctx-set-cwd-unknown! ctx)
(check (resolve-path-string "a.txt" ctx) => unknown-write-target)

(check-report)
