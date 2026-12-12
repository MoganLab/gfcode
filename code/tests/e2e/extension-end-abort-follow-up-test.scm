;; extension-end-abort-follow-up
;; abort 回合提前触发扩展 agent_end 时，钩子写入的会话条目仍必须排在
;; 本回合消息之后，保证落盘链顺序与内存消息顺序一致（恢复回放不乱序）。
;;
;; 语法
;; ----
;; (run-session-flow parsed cfg prompt emit finish file)
;;
;; 参数
;; ----
;; cfg：假请求函数（首轮返回 stop-reason "aborted"）、独立扩展注册表。
;;
;; 返回值
;; ----
;; 落盘顺序为 session、user、assistant(aborted)、custom_message、user、assistant。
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
  ;; 假请求：首轮模拟 ESC 中止，次轮正常停止
  (define (request p c msgs sp tools emit timeout)
    (set! calls (+ calls 1))
    (set! seen (map pi-user-message-content (filter pi-user-message? msgs)))
    (if (= calls 1)
      (pi-assistant-message (list (pi-text-block "partial"))
        :stop-reason "aborted"
        :usage       '((input . 100) (output . 50) (total . 150))
      ) ;pi-assistant-message
      (pi-assistant-message (list (pi-text-block "result")) :stop-reason "stop")
    ) ;if
  ) ;define
  ;; 扩展 agent_end 钩子：首轮结束时排队续轮消息（写入会话条目）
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
