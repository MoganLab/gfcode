;; tool-arguments-eof
;; 用模拟响应驱动真实 edit 校验、下一轮请求和会话写入。
;;
;; 语法
;; ----
;; (run-session-flow parsed cfg prompt emit finish file)
;;
;; 参数
;; ----
;; parsed 和 cfg 使用本地请求回调，file 是临时会话文件。
;;
;; 返回值
;; ----
;; 缺少路径的 edit 产生工具错误，下一轮请求成功，所有消息均能从 JSONL 读取。
(import (scheme base)
  (liii check)
  (liii json)
  (liii path)
  (liii uuid)
  (liii pi ai message)
  (liii pi ai api openai-completions core)
  (liii pi ai api openai-completions msg)
  (liii pi code core extensions)
  (only (liii pi code core tools) execute-tool-call)
  (liii pi code modes flow)
) ;import
(check-set-mode! 'report-failed)

(define (empty-edit)
  (openai-parse-response '(("choices"
                            . #((("message"
                                  ("tool_calls"
                                   . #((("id" . "call_1")
                                        ("function"
                                         ("name" . "edit")
                                         ("arguments" . " \t")))
                                     ) ;#
                                  ))
                                 ("finish_reason" . "tool_calls"))
                              ) ;#
                           ))
    200
  ) ;openai-parse-response
) ;define

(define (check-session file)
  (let* ((entries (map string->json (path-read-lines file)))
         (messages (map (lambda (e) (json-ref e "message")) (cdr entries)))
         (call (vector-ref (json-ref (cadr messages) "content") 0))
         (result (caddr messages))
        ) ;
    (check (map (lambda (m) (json-ref m "role")) messages)
      =>
      '("user" "assistant" "toolResult" "assistant")
    ) ;check
    (check (json-ref call "arguments") => '(()))
    (check (json-ref call "id") => "call_1")
    (check (json-ref result "toolCallId") => "call_1")
    (check-true (json-ref result "isError"))
    (check (json-ref (vector-ref (json-ref result "content") 0) "text")
      =>
      "path must be a string"
    ) ;check
    (check (json-ref (list-ref messages 3) "stopReason") => "stop")
  ) ;let*
) ;define

(let ((calls 0) (file (path->string (path-join (path-temp-dir) (uuid4)))))
  (define (request provider cfg msgs system tools emit timeout)
    (set! calls (+ calls 1))
    (if (= calls 1)
      (empty-edit)
      (let* ((wire (openai-build-messages msgs #f))
             (call (vector-ref (json-ref (vector-ref wire 1) "tool_calls") 0))
            ) ;
        (check (json-ref call "function" "arguments") => "{}")
        (pi-assistant-message (list (pi-text-block "done")) :stop-reason "stop")
      ) ;let*
    ) ;if
  ) ;define
  (dynamic-wind (lambda () #t)
    (lambda ()
      (run-session-flow '((no-skills . #t) (no-auto-compact . #t))
        (list '(tools "edit")
          (cons 'registry (make-extension-registry))
          (cons 'request-fn request)
          (cons 'execute-tool-call execute-tool-call)
          (cons 'config-dir (path-temp-dir))
        ) ;list
        "edit"
        #f
        (lambda (msgs) #t)
        file
      ) ;run-session-flow
      (check calls => 2)
      (check-session file)
    ) ;lambda
    (lambda () (when (file-exists? file) (delete-file file)))
  ) ;dynamic-wind
) ;let

(check-report)
