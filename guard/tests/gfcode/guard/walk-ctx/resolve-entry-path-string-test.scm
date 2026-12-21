;; resolve-entry-path-string
;; 目录项变更（如 mv 源）的路径解析：解析父目录但保留最终项名，不跟随
;; 最终符号链接。绝对路径取父目录 resolve 后拼接 basename；相对路径按
;; 当前 cwd 拼后再同样处理。cwd 不可定时返回 unknown-write-target。
;;
;; 语法
;; ----
;; (resolve-entry-path-string s ctx)
;;
;; 参数
;; ----
;; s : string?
;; 待解析的路径字符串。
;;
;; ctx : 上下文向量
;; make-ctx 构造，提供当前 cwd 用于解析相对路径。
;;
;; 返回值
;; ----
;; string?
;; 解析后的绝对路径字符串，父目录已 resolve、最终项名原样保留；
;; cwd 不可定时返回 'unknown-write-target。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

;; 绝对路径：父目录 resolve，最终项名保留。
(check (resolve-entry-path-string "/ws/link" (make-ctx "/anywhere"))
  =>
  "/ws/link"
) ;check

;; 相对路径：按 cwd 拼接后取父目录与项名。
(check (resolve-entry-path-string "link" (make-ctx "/ws")) => "/ws/link")

(check (resolve-entry-path-string "sub/link" (make-ctx "/ws"))
  =>
  "/ws/sub/link"
) ;check

;; cwd 不可定：返回 unknown-write-target。
(check
  (resolve-entry-path-string "link"
    (let ((ctx (make-ctx "/ws")))
      (ctx-set-cwd-unknown! ctx)
      ctx
    ) ;let
  ) ;resolve-entry-path-string
  =>
  'unknown-write-target
) ;check

(check-report)
