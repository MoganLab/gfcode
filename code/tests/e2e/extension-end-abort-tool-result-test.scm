;; extension-end-abort-tool-result
;; ESC 中止发生在工具执行期间时，本轮最后一条消息是 toolResult record
;; （如 bash 的 "Command aborted"），而非 assistant 消息或 JSON alist。
;; 结算时不应对其调用 assoc（type-error），且仍应识别为 abort 回合，
;; 让扩展 agent_end 先于 persist 触发。
;;
;; 语法
;; ----
;; (run-session-flow parsed cfg prompt emit finish file)
;;
;; 参数
;; ----
;; cfg：假请求函数（返回 toolUse 的 assistant 消息）、工具执行器在执行中
;; 触发中止信号并返回 isError 的工具结果，模拟用户在工具执行期间按 ESC。
;;
;; 返回值
;; ----
;; 流程不抛 type-error；扩展 agent_end 触发时本轮消息尚未落盘（仅
;; session 头与初始 user 消息），流程结束后 assistant 与 toolResult 均已落盘。
(import (scheme base)
  (liii go)
  (liii path)
  (liii uuid)
  (liii check)
  (liii list)
  (liii pi ai abort)
  (liii pi ai message)
  (liii pi code core extensions)
  (liii pi code modes flow)
  (liii pi code core compaction session)
) ;import
(check-set-mode! 'report-failed)
(let ((reg (make-extension-registry))
      (calls 0)
      (entries-at-agent-end (vector #f))
      (ch (make-chan 1))
      (file (path->string (path-join (path-temp-dir) (uuid4))))
     ) ;
  ;; 假请求：返回带 bash 工具调用的 assistant 消息（stop-reason toolUse）
  (define (request p c msgs sp tools emit timeout)
    (set! calls (+ calls 1))
    (pi-assistant-message
      (list (pi-tool-call-block "call_1" "bash" '((command . "sleep 100"))))
      :stop-reason "toolUse"
      :usage       '((input . 100) (output . 50) (total . 150))
    ) ;pi-assistant-message
  ) ;define
  ;; 假工具执行器：执行期间用户按 ESC（发中止信号），返回 isError 结果，
  ;; 模拟 gfsh "Command aborted" 后 pi-make-tool-result-msg 生成的 record
  (define (exec name . args)
    (chan-send! ch 'abort 0)
    (list (cons 'content
            (list (list (cons 'type "text") (cons 'text "Command aborted")))
          ) ;cons
      (cons 'isError #t)
    ) ;list
  ) ;define
  ;; 扩展 agent_end 钩子：记录触发时会话文件已落盘的条目数
  (pi-on! reg
    'agent_end
    (lambda (ev ctx)
      (vector-set! entries-at-agent-end 0 (length (pi-read-session-entries file)))
    ) ;lambda
  ) ;pi-on!
  (pi-abort-arm-chan! ch)
  (dynamic-wind (lambda () #t)
    (lambda ()
      (run-session-flow '((no-skills . #t) (no-auto-compact . #t))
        ;; tools 必须是工具名列表：get-active-tools 用它做成员检查，
        ;; 写成 '(tools) 会把 bash 当非激活工具 block 掉，工具执行器永远
        ;; 不会被调用，abort 信号发不出去，循环无限续轮（表现为测试卡死）
        (list (cons 'tools '("bash"))
          (cons 'registry reg)
          (cons 'request-fn request)
          (cons 'execute-tool-call exec)
          (cons 'config-dir (path-temp-dir))
        ) ;list
        "plan"
        #f
        (lambda (msgs) #t)
        file
      ) ;run-session-flow
      (check calls => 1)
      ;; abort 场景下扩展 agent_end 先于 persist：触发时只有 session 头与
      ;; 初始 user 消息落盘，assistant 与 toolResult 尚未写入
      (check (vector-ref entries-at-agent-end 0) => 2)
      ;; 流程结束后本轮消息已落盘（session + user + assistant + toolResult）
      (check (length (pi-read-session-entries file)) => 4)
    ) ;lambda
    (lambda ()
      (pi-abort-reset!)
      (when (file-exists? file) (delete-file file))
    ) ;lambda
  ) ;dynamic-wind
) ;let

(check-report)
