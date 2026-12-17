;; pi-compact-session!
;; 对会话文件执行一次压缩流程。
;;
;; 语法
;; ----
;; (pi-compact-session! config file-path settings . opt-timeout opt-reason request-fn)
;;
;; 参数
;; ----
;; config : list
;; Agent 配置 alist。
;;
;; file-path : string
;; 会话文件路径。
;;
;; settings : pi-compaction-settings
;; 压缩配置记录。
;;
;; opt-timeout : integer（可选）
;; 摘要生成超时秒数，缺省为 600。
;;
;; opt-reason : string（可选）
;; 压缩触发原因，缺省为 "manual"。
;;
;; 返回值
;; ----
;; request-fn 为可选摘要请求桩。返回 pi-compaction-result，历史过短抛 compact-error。
;; 包含 id、summary、first-kept-entry-id 等字段的压缩结果。

(import (liii check)
  (liii base)
  (liii path)
  (liii pi ai message)
  (liii pi code core session-manager)
  (liii pi code core session-projection)
  (liii string)
  (liii uuid)
  (liii pi code core compaction session)
  (liii pi code core compaction tokens)
) ;import

(check-set-mode! 'report-failed)

;; 1. 验证为过程对象
(check-true (procedure? pi-compact-session!))

;; 2. 会话内容过短时抛出 compact-error

(define tmp-file
  (path-join (path-temp-dir) "pi-compact-session-bang-test.jsonl")
) ;define

(when (path-exists? tmp-file)
  (path-unlink tmp-file)
) ;when

(check-catch 'compact-error
  (pi-compact-session! '()
    (path->string tmp-file)
    (make-pi-compaction-settings #t 100 100)
  ) ;pi-compact-session!
) ;check-catch

(when (path-exists? tmp-file)
  (path-unlink tmp-file)
) ;when

(let* ((file (path->string (path-join (path-temp-dir) (uuid4))))
       (settings (make-pi-compaction-settings #t 0 1))
       (prompt "")
      ) ;
  (define (summary p c msgs sp tools emit timeout)
    (set! prompt (pi-user-message-content (car msgs)))
    (pi-assistant-message (list (pi-text-block "digest-1")))
  ) ;define
  (save-session-header! file "id" "ts" ".")
  (persist-new-messages! file
    '()
    (list (pi-user-message "hidden-history")
      (pi-assistant-message (list (pi-text-block "retained"))
        :usage '((totalTokens . 118000))
      ) ;pi-assistant-message
    ) ;list
  ) ;persist-new-messages!
  (pi-compact-session! '() file settings 5 "manual" summary)
  (let-values (((msgs state diag) (pi-build-session-projection (pi-read-session-entries file)))
              ) ;
    (check (pi-context-token-estimate-usage-tokens (pi-context-token-estimate msgs))
      =>
      0
    ) ;check
  ) ;let-values
  (persist-new-messages! file '() (list (pi-user-message "current-question")))
  (pi-compact-session! '() file settings 5 "manual" summary)
  (check-true (string-contains? prompt "digest-1"))
  (check-true (string-contains? prompt "retained"))
  (check-false (string-contains? prompt "hidden-history"))
  (check-false (string-contains? prompt "current-question"))
  (path-unlink (path file))
) ;let*

(check-report)
