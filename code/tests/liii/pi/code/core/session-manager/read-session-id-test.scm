;; read-session-id
;; 从 Pi/gf 共用 JSONL 会话头读取稳定的 session id。
;;
;; 语法
;; ----
;; (read-session-id file)
;;
;; 参数
;; ----
;; file : string? 会话 JSONL 文件。
;;
;; 返回值
;; ----
;; string? 返回首个 session 头部的 id。

(import (scheme base)
  (liii check)
  (liii path)
  (liii uuid)
  (liii pi code core session-manager)
) ;import
(check-set-mode! 'report-failed)
(let ((file
        (path->string (path-join (path-temp-dir) (string-append (uuid7) ".jsonl")))
      ) ;file
     ) ;
  (dynamic-wind (lambda ()
                  (save-session-header! file "shared-session-id"
                    "2026-01-02T03:04:05Z" "/tmp/work"
                  ) ;save-session-header!
                ) ;lambda
    (lambda () (check (read-session-id file) => "shared-session-id"))
    (lambda () (path-unlink file))
  ) ;dynamic-wind
) ;let

(check-report)
