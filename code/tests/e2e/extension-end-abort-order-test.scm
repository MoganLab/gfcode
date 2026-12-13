;; extension-end-abort-order
;; 用户中止（ESC）后，扩展 agent_end（如 TPS）只需内存 usage、不依赖落盘，
;; 应在 persist 落盘之前触发，缩短 ESC → TPS 上屏延迟。
;;
;; 语法
;; ----
;; (run-session-flow parsed cfg prompt emit finish file)
;;
;; 参数
;; ----
;; cfg：假请求函数（返回 stop-reason "aborted"）、独立扩展注册表。
;;
;; 返回值
;; ----
;; 扩展 agent_end 触发时会话文件尚无 abort 的 assistant 消息；
;; 流程结束后 abort 消息已落盘。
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
      (entries-at-agent-end (vector #f))
      (file (path->string (path-join (path-temp-dir) (uuid4))))
     ) ;
  ;; 假请求：直接返回被中止的 assistant 消息，模拟 ESC 后流式层结算
  (define (request p c msgs sp tools emit timeout)
    (set! calls (+ calls 1))
    (pi-assistant-message (list (pi-text-block "partial"))
      :stop-reason "aborted"
      :usage       '((input . 100) (output . 50) (total . 150))
    ) ;pi-assistant-message
  ) ;define
  ;; 扩展 agent_end 钩子：记录触发时会话文件已落盘的条目数
  (pi-on! reg
    'agent_end
    (lambda (ev ctx)
      (vector-set! entries-at-agent-end 0 (length (pi-read-session-entries file)))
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
      (check calls => 1)
      ;; 扩展 agent_end 确实被触发（entries-at-agent-end 已被赋值为整数）
      (check-true (integer? (vector-ref entries-at-agent-end 0)))
      ;; abort 场景下扩展 agent_end 先于 persist：触发时只有 session 头与
      ;; 初始 user 消息落盘，abort 的 assistant 消息尚未写入
      (check (vector-ref entries-at-agent-end 0) => 2)
      ;; 流程结束后 abort 的 assistant 消息已落盘（session + user + assistant）
      (check (length (pi-read-session-entries file)) => 3)
    ) ;lambda
    (lambda () (when (file-exists? file) (delete-file file)))
  ) ;dynamic-wind
) ;let

(check-report)
