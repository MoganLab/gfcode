;; extension-end-follow-up
;; 已结束的回合持久化后，清单和用户补充按序进入新回合。
;;
;; 语法
;; ----
;; (run-session-flow parsed cfg prompt emit finish file)
;;
;; 参数
;; ----
;; cfg：假请求函数、独立扩展注册表。
;;
;; 返回值
;; ----
;; 无须新输入即可续轮；多个触发只执行一次，用户消息不重复保存。
(import (scheme base)
  (liii path)
  (liii uuid)
  (liii check)
  (liii list)
  (liii pi ai message)
  (liii pi code core extensions)
  (liii pi code modes flow)
  (liii pi code core compaction session)
) ;import
(check-set-mode! 'report-failed)
(let ((reg (make-extension-registry))
      (calls 0)
      (seen '())
      (file (path->string (path-join (path-temp-dir) (uuid4))))
     ) ;
  (define (request p c msgs sp tools emit timeout)
    (set! calls (+ calls 1))
    (set! seen (map pi-user-message-content (filter pi-user-message? msgs)))
    (pi-assistant-message (list (pi-text-block "result")) :stop-reason "stop")
  ) ;define
  (pi-on! reg
    'agent_end
    (lambda (ev ctx)
      (when (= calls 1)
        (let ((extra (extension-context-extra ctx)))
          ((cdr (assq 'send-message! extra)) "list" "steps" #t 'follow-up #t)
          ((cdr (assq 'send-user-message! extra)) "my refinement" 'follow-up #t)
        ) ;let
      ) ;when
    ) ;lambda
  ) ;pi-on!
  (dynamic-wind (lambda () #t)
    (lambda ()
      (run-session-flow '((no-skills . #t) (no-auto-compact . #t))
        (list '(tools)
          (cons 'registry reg)
          (cons 'request-fn request)
          (cons 'config-dir (path-temp-dir))
        ) ;list
        "plan"
        #f
        (lambda (msgs) #t)
        file
      ) ;run-session-flow
      (check calls => 2)
      (check seen => '("plan" "steps" "my refinement"))
      (check
        (map
          (lambda (e)
            (if (assoc "message" e)
              (cdr (assoc "role" (cdr (assoc "message" e))))
              (cdr (assoc "type" e))
            ) ;if
          ) ;lambda
          (pi-read-session-entries file)
        ) ;map
        =>
        '("session" "user" "assistant" "custom_message" "user" "assistant")
      ) ;check
    ) ;lambda
    (lambda () (when (file-exists? file) (delete-file file)))
  ) ;dynamic-wind
) ;let

(check-report)
