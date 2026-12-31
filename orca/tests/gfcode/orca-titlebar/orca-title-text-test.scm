;; orca-title-text
;; 构建终端标题文本。闲置用 - 标记，工作用 ⠋ 标记，格式
;; π <marker> <session> - <cwd>；无 session 时省略 session 段。
;;
;; 语法
;; ----
;; (orca-title-text ctx working?)
;;
;; 参数
;; ----
;; ctx : (or #f extension-context?)
;; 扩展上下文，session-id 取自其 session-id 字段。
;;
;; working? : boolean?
;; 是否处于工作状态。
;;
;; 返回值
;; ----
;; string?
;; 标题文本。

(import (scheme base)
  (liii check)
  (liii string)
  (liii path)
  (liii pi code core extensions)
  (gfcode orca-titlebar)
) ;import

(check-set-mode! 'report-failed)

(define (make-fake-context session-file)
  (make-extension-context
    :session-id session-file
    :cwd        "."
    :model      #f
    :registry   (make-extension-registry)
    :extra      '()
    :notify     #f
    :has-ui     #f
  ) ;make-extension-context
) ;define

;; 1. idle 标题：marker 为 -
(let ((ctx (make-fake-context "/tmp/2026-12-25_abc.jsonl")))
  (check (string-contains? (orca-title-text ctx #f) "π - ") => #t)
  (check (string-contains? (orca-title-text ctx #f) "abc") => #t)
) ;let

;; 2. working 标题：marker 为 ⠋
(let ((ctx (make-fake-context "/tmp/2026-12-25_abc.jsonl")))
  (check (string-contains? (orca-title-text ctx #t) "π ⠋ ") => #t)
) ;let

;; 3. 会话文件名去掉 .jsonl 后缀作为 session 名
(let ((ctx (make-fake-context "/tmp/sessions/2026-01-02_sessid.jsonl")))
  (check (string-contains? (orca-title-text ctx #f) "sessid") => #t)
  (check (string-contains? (orca-title-text ctx #f) ".jsonl") => #f)
) ;let

;; 4. 无 session-id 时标题只用 cwd（不崩溃）
(let ((ctx (make-fake-context #f)))
  (check (string-contains? (orca-title-text ctx #f) "π - ") => #t)
) ;let

(check-report)
