;; resolve-path-word
;; 将词节点展开为字符串后规范为绝对路径；展开失败或 cwd 未知时返回
;; unknown-write-target。
;;
;; 语法
;; ----
;; (resolve-path-word word ctx)
;;
;; 参数
;; ----
;; word : any?
;; 字符串、符号或词节点，由 expand-word-to-string 展开。
;; ctx : 上下文向量
;;
;; 返回值
;; ----
;; string? 或 symbol?
;; 绝对路径字符串；展开失败或 cwd 未知时返回 unknown-write-target。

(import (scheme base) (liii check) (liii path) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define ctx (make-ctx "/ws"))
(ctx-put-var! ctx "OUT" "a.txt")

;; 可静态展开的词解析为绝对路径，basename 不变。
(check
  (path-name (path (resolve-path-word '(sh-ref "OUT") ctx)))
  =>
  "a.txt"
) ;check
;; 不可展开的词（命令替换）返回 unknown-write-target。
(check (resolve-path-word '(sh-cmd "mktemp") ctx) => unknown-write-target)
;; cwd 未知时即使可展开也返回 unknown-write-target。
(ctx-set-cwd-unknown! ctx)
(check (resolve-path-word "a.txt" ctx) => unknown-write-target)

(check-report)
