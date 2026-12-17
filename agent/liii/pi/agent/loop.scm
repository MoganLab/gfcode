;;
;; Ported from @earendil-works/pi-coding-agent (https://github.com/earendil-works/pi)
;; Original work Copyright (c) 2025 Mario Ortiz Manero / Earendil Works
;; Goldfish Scheme port Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi agent loop)
  (import (scheme base)
    (liii string)
    (liii list)
    (liii pi ai abort)
    (liii pi ai config runtime)
    (liii pi ai message)
    (liii pi ai time)
    (liii pi ai dispatch)
    (liii pi agent compaction-recovery)
    (liii pi agent tools)
    (liii pi agent cost)
    (liii pi agent budget)
    (liii pi agent loop-queue)
  ) ;import
  (export pi-step-agent-turn pi-notify-turn-end pi-emit-agent-end
    pi-finish-agent-turn pi-emit-agent-error pi-maybe-compact pi-handle-tool-use
    run-agent-loop pi-resolve-turn-system-prompt
  ) ;export
  (begin

    (define (%ext-emit config)
      (let ((val (pi-cfg-ref config 'emit-extension-event)))
        (and (procedure? val) val)
      ) ;let
    ) ;define

    (define (%resolve-effective-cfg config)
      (let ((prepare (pi-cfg-ref config 'prepare-request #f)))
        (if (procedure? prepare) (prepare config) config)
      ) ;let
    ) ;define

    (define* (pi-step-agent-turn config msgs system-prompt emit timeout request-fn)
      (let* ((eff-cfg (%resolve-effective-cfg config))
             (context (%extension-field (%ext-emit config) 'context 'messages msgs list?))
             (active (pi-cfg-ref config 'get-active-tools))
             (active-tools (if active (active) (pi-cfg-ref eff-cfg 'tools '())))
             (eff-cfg (pi-cfg-set eff-cfg 'tools active-tools))
             (provider (pi-cfg-ref eff-cfg 'provider "google"))
             (on-stream-ev
               (if (procedure? emit)
                 (lambda (ev)
                   (let ((usage (pi-agent-assoc-val 'usage "usage" ev '())))
                     (emit 'message_update usage ev)
                   ) ;let
                 ) ;lambda
                 #f
               ) ;if
             ) ;on-stream-ev
             (raw-resp (request-fn provider eff-cfg context system-prompt
                         active-tools on-stream-ev timeout
                       ) ;request-fn
             ) ;raw-resp
             (recovered-context-box (pi-cfg-ref config 'overflow-context-box #f))
             (recovered-context (and (vector? recovered-context-box)
                                  (list? (vector-ref recovered-context-box 0))
                                  (vector-ref recovered-context-box 0)
                                ) ;and
             ) ;recovered-context
             (effective-context (or recovered-context msgs))
             (resp (pi-agent-attach-cost raw-resp eff-cfg))
            ) ;
        (when (procedure? emit)
          (emit 'message_start resp)
          ;; 结算事件用回填后的副本；落盘历史（new-msgs）保留原始 usage
          (emit 'message_end (pi-agent-carry-last-usage resp effective-context))
        ) ;when
        (let* ((new-msgs (append effective-context (list resp)))
               (stop-reason (if (pi-assistant-message? resp)
                              (pi-assistant-message-stop-reason resp)
                              (pi-agent-assoc-val 'stopReason "stopReason" resp "")
                            ) ;if
               ) ;stop-reason
               (content (if (pi-assistant-message? resp)
                          (pi-assistant-message-content resp)
                          (pi-agent-assoc-val 'content "content" resp '())
                        ) ;if
               ) ;content
               (tool-calls (pi-filter-tool-calls content))
              ) ;
          (values new-msgs stop-reason tool-calls resp)
        ) ;let*
      ) ;let*
    ) ;define*

    (define (pi-notify-turn-end emit assistant-msg tool-results)
      (when (procedure? emit)
        (emit 'turn_end assistant-msg tool-results)
      ) ;when
    ) ;define

    (define (pi-emit-agent-end emit final-msgs stop-reason config)
      (when (procedure? emit)
        (let* ((aborted? (equal? stop-reason "aborted"))
               (summary (pi-agent-session-cost-summary final-msgs config))
               (cost (cdr (assoc 'totalCost summary)))
               (savings (cdr (assoc 'totalSavings summary)))
              ) ;
          (emit 'agent_end final-msgs #f cost savings)
          (emit 'agent_settled aborted?)
        ) ;let*
      ) ;when
      ;; 同步桥接到扩展事件系统：payload 携带 final-msgs 供扩展统计 usage
      (let ((ext-emit (%ext-emit config)))
        (when (and ext-emit (not (pi-cfg-ref config 'defer-agent-end?)))
          (ext-emit 'agent_end (list (cons 'messages final-msgs)))
        ) ;when
      ) ;let
    ) ;define

    (define (pi-finish-agent-turn new-msgs stop-reason tool-calls emit config resp)
      (let ((final-msgs
              (if (equal? stop-reason "length")
                (if (null? tool-calls)
                  new-msgs
                  (append new-msgs (pi-fail-tool-calls-length tool-calls emit))
                ) ;if
                new-msgs
              ) ;if
            ) ;final-msgs
           ) ;
        (pi-notify-turn-end emit resp #())
        (pi-emit-agent-end emit final-msgs stop-reason config)
        final-msgs
      ) ;let
    ) ;define

    (define (pi-emit-agent-error err-msg msgs emit config)
      (let* ((resp (pi-agent-attach-cost err-msg config))
             (final-msgs (append msgs (list resp)))
            ) ;
        (when (procedure? emit)
          (emit 'turn_start)
          (emit 'message_start resp)
          ;; 事件上报使用回填后的 resp；返回/落盘保留原始占位 usage
          (emit 'message_end (pi-agent-carry-last-usage resp msgs))
          (emit 'turn_end resp #())
        ) ;when
        (pi-emit-agent-end emit final-msgs "error" config)
        final-msgs
      ) ;let*
    ) ;define

    (define (pi-maybe-compact compaction msgs)
      (if
        (and (pair? compaction)
          (procedure? (cdr (or (assoc 'compactor compaction) '(#f . #f))))
        ) ;and
        (let ((res ((cdr (assoc 'compactor compaction)) msgs)))
          (if (and (pair? res) (list? res)) res msgs)
        ) ;let
        msgs
      ) ;if
    ) ;define

    (define (pi-handle-tool-use new-msgs tool-calls emit timeout config resp)
      (let*-values (((tools-res terminated?)
                     (pi-execute-tool-calls-with-status tool-calls emit timeout config)
                    ) ;
                   ) ;
        (let* ((all-msgs (append new-msgs tools-res))
               (res-vec (pi-extract-tool-result-blocks all-msgs (length tools-res)))
              ) ;
          (pi-notify-turn-end emit resp res-vec)
          (values all-msgs terminated?)
        ) ;let*
      ) ;let*-values
    ) ;define

    (define (%make-max-turns-error)
      (pi-assistant-message '()
        :stop-reason   "error"
        :error-message "Maximum turns limit reached"
        :usage         '((input . 0) (output . 0) (total . 0))
      ) ;pi-assistant-message
    ) ;define

    (define (%make-session-timeout-error)
      (pi-assistant-message '()
        :stop-reason "error"
        :error-message
        "Session timeout exceeded: total execution deadline reached"
        :usage '((input . 0) (output . 0) (total . 0))
      ) ;pi-assistant-message
    ) ;define

    (define* (pi-resolve-turn-system-prompt system-prompt
               tool-calls
               (turn #f)
               (max-turns #f)
               (remaining-sec #f)
               (deadline-sec #f)
               (session-timeout #f)
             ) ;pi-resolve-turn-system-prompt
      (let ((base (if (procedure? system-prompt) (system-prompt tool-calls) system-prompt))
           ) ;
        (if (number? turn)
          (let ((warning (pi-budget-warning turn max-turns remaining-sec deadline-sec session-timeout)
                ) ;warning
               ) ;
            (if (string? warning) (string-append base "\n\n" warning) base)
          ) ;let
          base
        ) ;if
      ) ;let
    ) ;define*

    (define (%run-agent-turn config msgs compaction emit timeout request-fn
              system-prompt turn max-turns deadline-sec session-timeout
              last-tool-calls
            ) ;%run-agent-turn
      (let ((ext-emit (%ext-emit config)))
        (when ext-emit
          (ext-emit 'turn_start (list (cons 'turn turn)))
        ) ;when
        (let* ((msgs (pi-maybe-compact compaction msgs))
               (msgs (%maybe-inject-steering! msgs config emit))
               (rem-sec (if deadline-sec (- deadline-sec (pi-current-monotonic-seconds)) #f))
               (turn-sp (pi-resolve-turn-system-prompt system-prompt
                          last-tool-calls turn max-turns rem-sec deadline-sec
                          session-timeout
                        ) ;pi-resolve-turn-system-prompt
               ) ;turn-sp
              ) ;
          (let*-values (((new-msgs stop-reason tool-calls resp)
                         (pi-step-agent-turn config msgs turn-sp emit timeout request-fn)
                        ) ;
                       ) ;
            (if (equal? stop-reason "toolUse")
              (let*-values (((all-msgs terminated?)
                             (pi-handle-tool-use new-msgs tool-calls emit timeout config resp)
                            ) ;
                           ) ;
                (if terminated?
                  (list (cons 'action 'stop-check)
                    (cons 'msgs all-msgs)
                    (cons 'stop-reason "stop")
                    (cons 'tool-calls tool-calls)
                    (cons 'resp resp)
                  ) ;list
                  (list (cons 'action 'continue)
                    (cons 'msgs all-msgs)
                    (cons 'stop-reason "toolUse")
                    (cons 'tool-calls tool-calls)
                    (cons 'resp resp)
                  ) ;list
                ) ;if
              ) ;let*-values
              (let ((hard-stop? (or (equal? stop-reason "error") (equal? stop-reason "aborted"))))
                (list (cons 'action (if hard-stop? 'hard-stop 'stop-check))
                  (cons 'msgs new-msgs)
                  (cons 'stop-reason stop-reason)
                  (cons 'tool-calls tool-calls)
                  (cons 'resp resp)
                ) ;list
              ) ;let
            ) ;if
          ) ;let*-values
        ) ;let*
      ) ;let
    ) ;define

    (define (%stop-or-continue msgs stop-reason tool-calls emit config resp k)
      (let ((next-msgs (%natural-stop-continue msgs config emit)))
        (if next-msgs
          (k next-msgs)
          (pi-finish-agent-turn msgs stop-reason tool-calls emit config resp)
        ) ;if
      ) ;let
    ) ;define

    (define* (run-agent-loop config
               initial-messages
               system-prompt
               (emit #f)
               (timeout 600)
               (max-turns 0)
               (session-timeout 0)
               (compaction #f)
               (request-fn pi-request-provider-stream)
               (emit-initial? #t)
             ) ;run-agent-loop
      (when (procedure? emit)
        (emit 'agent_start)
        (emit 'turn_start)
        (when emit-initial?
          (for-each (lambda (m) (emit 'message_start m) (emit 'message_end m))
            initial-messages
          ) ;for-each
        ) ;when
      ) ;when
      (let* ((ext-emit (%ext-emit config))
             (system-prompt (if ext-emit (%start-extension-run ext-emit system-prompt) system-prompt)
             ) ;system-prompt
             (start-sec (pi-current-monotonic-seconds))
             (deadline-sec (if (and (number? session-timeout) (> session-timeout 0))
                             (+ start-sec session-timeout)
                             #f
                           ) ;if
             ) ;deadline-sec
            ) ;
        (let loop
          ((msgs initial-messages) (turn 0) (last-tool-calls '()))
          (cond
            ;; 用户中止（ESC）：不再发起新一轮请求，直接以 aborted 结算；
            ;; 已在途的流式请求由 stream 层检查点中止。
            ;; 注意：pi-emit-agent-end 返回 emit 回调的结果（非消息列表），
            ;; 必须显式返回 msgs，否则下游 persist-new-messages! 会把
            ;; #t/#f 当消息列表处理而报 type-error
            ((pi-aborted?) (pi-emit-agent-end emit msgs "aborted" config) msgs)
            ((and (number? session-timeout) (< session-timeout 0))
             (pi-emit-agent-error (%make-session-timeout-error) msgs emit config)
            ) ;
            ((and deadline-sec (> (pi-current-monotonic-seconds) deadline-sec))
             (pi-emit-agent-error (%make-session-timeout-error) msgs emit config)
            ) ;
            ((and (> max-turns 0) (>= turn max-turns))
             (pi-emit-agent-error (%make-max-turns-error) msgs emit config)
            ) ;
            (else
              (let* ((recovered-context-box (vector #f))
                     (cfg (pi-cfg-set (pi-cfg-set config 'turn-index turn)
                            'overflow-context-box
                            recovered-context-box
                          ) ;pi-cfg-set
                     ) ;cfg
                     (decision (%run-agent-turn cfg
                                 msgs
                                 compaction
                                 emit
                                 timeout
                                 (pi-request-with-overflow-recovery request-fn compaction recovered-context-box)
                                 system-prompt
                                 turn
                                 max-turns
                                 deadline-sec
                                 session-timeout
                                 last-tool-calls
                               ) ;%run-agent-turn
                     ) ;decision
                     (d-msgs (cdr (assq 'msgs decision)))
                     (d-stop (cdr (assq 'stop-reason decision)))
                     (d-tc (cdr (assq 'tool-calls decision)))
                     (d-resp (cdr (assq 'resp decision)))
                    ) ;
                (let ((ext (%ext-emit cfg)))
                  (when ext
                    (ext 'turn_end (list (cons 'turn turn) (cons 'message d-resp)))
                  ) ;when
                ) ;let
                (cond
                 ((eq? (cdr (assq 'action decision)) 'continue)
                  (when (procedure? emit)
                    (emit 'turn_start)
                  ) ;when
                  (loop d-msgs (+ turn 1) d-tc)
                 ) ;
                 ((eq? (cdr (assq 'action decision)) 'hard-stop)
                  (pi-finish-agent-turn d-msgs d-stop d-tc emit config d-resp)
                 ) ;
                 (else
                   ;; 自然停止前轮询点：steering 优先，其次 follow-up
                   ;; （含工具批次 terminate 后的场景，对齐上游不阻断排队消息）
                   (%stop-or-continue d-msgs
                     d-stop
                     d-tc
                     emit
                     config
                     d-resp
                     (lambda (next) (loop next (+ turn 1) d-tc))
                   ) ;%stop-or-continue
                 ) ;else
                ) ;cond
              ) ;let*
            ) ;else
          ) ;cond
        ) ;let
      ) ;let*
    ) ;define*

  ) ;begin
) ;define-library
