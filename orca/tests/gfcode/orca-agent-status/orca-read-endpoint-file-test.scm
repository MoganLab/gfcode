;; orca-read-endpoint-file
;; 读取 Orca agent hook 坐标环境文件，逐行解析 KEY=VALUE 与 set KEY=VALUE，
;; 注释行（# 开头）与空行返回 #f，无效行返回 #f。
;;
;; 语法
;; ----
;; (orca-read-endpoint-file path)
;;
;; 参数
;; ----
;; path : string
;; 环境文件路径。
;;
;; 返回值
;; ----
;; list?
;; 解析结果列表，每项为 (key . value) 或 #f。

(import (scheme base)
  (liii check)
  (liii list)
  (liii path)
  (liii string)
  (liii os)
  (liii pi ai time)
  (gfcode orca-agent-status)
) ;import

(check-set-mode! 'report-failed)

(define (write-line! port text)
  (display text port)
  (newline port)
) ;define

(define (write-endpoint-file path)
  (call-with-output-file path
    (lambda (port)
      (write-line! port "ORCA_AGENT_HOOK_PORT=7070")
      (write-line! port "set ORCA_AGENT_HOOK_TOKEN=tok-from-file")
      (write-line! port "# a comment line")
      (write-line! port "")
      (write-line! port "BAD LINE WITHOUT EQUALS")
      (write-line! port "ORCA_AGENT_HOOK_ENV=prod")
    ) ;lambda
  ) ;call-with-output-file
) ;define

(define (tmp-dir-for prefix)
  (path->string
    (path-resolve (string-append prefix (number->string (pi-current-monotonic-millis)))
    ) ;path-resolve
  ) ;path->string
) ;define

;; 1. 解析 POSIX KEY=VALUE 与 set KEY=VALUE，过滤注释/空行/无效行
(let* ((tmp-dir (tmp-dir-for "/tmp/gfcode-orca-ep-"))
       (endpoint-file (path->string (path-join (path tmp-dir) "endpoint.env")))
       (_ (mkdir tmp-dir))
      ) ;
  (write-endpoint-file endpoint-file)
  (let ((entries (filter pair? (orca-read-endpoint-file endpoint-file))))
    (check (cdr (assoc "ORCA_AGENT_HOOK_PORT" entries)) => "7070")
    (check (cdr (assoc "ORCA_AGENT_HOOK_TOKEN" entries)) => "tok-from-file")
    (check (cdr (assoc "ORCA_AGENT_HOOK_ENV" entries)) => "prod")
    (check (length entries) => 3)
  ) ;let
  (rmdir tmp-dir)
) ;let*

;; 2. 保留 #f 占位以反映被过滤的行（注释/空行/无效行）
(let* ((tmp-dir (tmp-dir-for "/tmp/gfcode-orca-ep2-"))
       (endpoint-file (path->string (path-join (path tmp-dir) "endpoint.env")))
       (_ (mkdir tmp-dir))
      ) ;
  (write-endpoint-file endpoint-file)
  (let ((all (orca-read-endpoint-file endpoint-file)))
    (check (length all) => 6)
    (check (car all) => (cons "ORCA_AGENT_HOOK_PORT" "7070"))
  ) ;let
  (rmdir tmp-dir)
) ;let*

(check-report)
