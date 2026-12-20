;; expand-word-to-string
;; 把词节点静态展开为字符串；不可定（命令替换、未定义变量等）返回 #f。
;;
;; 语法
;; ----
;; (expand-word-to-string word ctx)
;;
;; 参数
;; ----
;; word : any?
;; 字符串、符号或词节点：sh-ref（变量，名字为字符串）、sh-tilde（~）、
;; sh-concat（拼接）、sh-cmd / sh-proc-in（命令替换）。
;; ctx : 上下文向量
;;
;; 返回值
;; ----
;; string? 或 #f
;; 静态可定返回字符串，否则 #f。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define ctx (make-ctx "/ws"))
(ctx-put-var! ctx "OUT" "a.txt")

;; 字面字符串原样返回。
(check (expand-word-to-string "a.txt" ctx) => "a.txt")
;; 符号转为字符串。
(check (expand-word-to-string 'foo ctx) => "foo")
;; 已知变量展开为值。
(check (expand-word-to-string '(sh-ref "OUT") ctx) => "a.txt")
;; 波浪号展开为 home 目录或 #f。
(check-true
  (let ((h (home-dir)))
    (or (not h) (equal? (expand-word-to-string '(sh-tilde) ctx) h))
  ) ;let
) ;check-true
;; 拼接：各部分均可定才拼接。
(check (expand-word-to-string '(sh-concat "x" "y") ctx) => "xy")
(check (expand-word-to-string '(sh-concat "x" (sh-ref "OUT")) ctx) => "xa.txt")
;; 任一部分不可定则整体 #f。
(check (expand-word-to-string '(sh-concat "x" (sh-cmd "mktemp")) ctx) => #f)
;; 命令替换不可定。
(check (expand-word-to-string '(sh-cmd "mktemp") ctx) => #f)
;; 未知变量回退到环境变量，可能为字符串或 #f。
(check-true
  (let ((v (expand-word-to-string '(sh-ref "NO_SUCH_VAR_GF_GUARD_12345") ctx)))
    (or (string? v) (not v))
  ) ;let
) ;check-true

(check-report)
