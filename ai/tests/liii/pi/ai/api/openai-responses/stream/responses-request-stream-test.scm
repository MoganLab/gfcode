;; responses-request-stream
;; 流式请求不需要会话文件即可发送缓存键。
;;
;; 语法
;; ----
;; (responses-request-stream config messages system-instruction tool-names on-event timeout)
;;
;; 参数
;; ----
;; config 指向本地 Responses stub；messages 为用户消息，on-event 可为 #f。
;;
;; 返回值
;; ----
;; 返回助手消息，其 usage 包含 stub 在收到非空键时报告的 cacheRead。

(import (scheme base)
  (liii check)
  (liii subprocess)
  (liii pi ai message)
  (liii pi ai api openai-responses stream)
) ;import

(check-set-mode! 'report-failed)

(let* ((stub (if (file-exists? "tests/stub_responses_server.py")
               "tests/stub_responses_server.py"
               "ai/tests/stub_responses_server.py"
             ) ;if
       ) ;stub
       (server (process-spawn (list "python3" stub) :stdout 'pipe))
      ) ;
  (dynamic-wind (lambda () #t)
    (lambda ()
      (let* ((url (string-append "http://127.0.0.1:" (substring (process-read-line server) 5))
             ) ;url
             (cfg
               `((provider . "local")
                 (session-id . "stream-session")
                 (model-id . "test")
                 (model-meta (base-url . ,url))
                 (api-key . "test-key"))
             ) ;cfg
             (resp (responses-request-stream cfg (list (pi-user-message "hi")) "sys" '() #f 10)
             ) ;resp
            ) ;
        (check (cdr (assoc 'cacheRead (pi-assistant-message-usage resp))) => 6)
      ) ;let*
    ) ;lambda
    (lambda () (process-kill server))
  ) ;dynamic-wind
) ;let*

(check-report)
