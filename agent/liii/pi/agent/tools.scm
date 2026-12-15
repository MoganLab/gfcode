;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi agent tools)
  (import (scheme base)
    (liii json)
    (liii string)
    (liii list)
    (liii pi ai abort)
    (liii pi ai config runtime)
    (liii pi ai message)
    (liii pi ai tools definition)
    (liii pi ai tools result)
    (liii pi agent tools-compat)
    (liii pi agent tools-shared)
    (liii pi agent tools-exec)
  ) ;import
  (export pi-agent-assoc-val pi-first-block-from-content
    pi-extract-tool-result-text pi-make-tool-result-msg pi-execute-one-tool-call
    pi-execute-one-tool-call-with-status pi-execute-tool-calls
    pi-execute-tool-calls-with-status pi-fail-tool-calls-length
    pi-filter-tool-calls pi-extract-tool-result-blocks extract-assistant-text
    pi-batch-sequential?
  ) ;export
  (begin

    ;; ---- 单个调用的生命周期拆为四段：preflight（串行）→ 执行 →
    ;; 落定（end 事件，按完成顺序）→ 提交（toolResult 消息，按源顺序）。
    ;; 串行与并行分发共用同一套段函数（执行/落定/提交见 tools-exec），
    ;; 保证事件协议一致

    ;; preflight 结果记录：state 为 ready / blocked / skipped；
    ;; settled 为已落定的 (tool-msg . term?)（blocked/skipped 在 preflight
    ;; 阶段立即落定）；ready 携带扩展改写后的 effective-args
    (define (%preflight-entry call state args settled)
      (list (cons 'call call)
        (cons 'state state)
        (cons 'args args)
        (cons 'settled settled)
      ) ;list
    ) ;define

    (define (%call-name call)
      (let-values (((_id name _args) (%tool-call-fields call)))
        name
      ) ;let-values
    ) ;define

    ;; preflight：按源顺序发 tool_execution_start、跑扩展 tool_call 钩子与
    ;; active-tools 检查；拦截/中止立即落定结果，通过者进入执行阶段
    (define (%preflight-one-call call emit opt-config batch-term?)
      (let-values (((id name args) (%tool-call-fields call)))
        (cond (batch-term? (%settle-skipped call
                             emit
                             "Tool call skipped: previous tool call terminated the run"
                           ) ;%settle-skipped
              ) ;batch-term?
              ((pi-aborted?) (%settle-skipped call emit "Tool call aborted by user"))
              (else
                (let* ((reg-emit (%reg-emit-of opt-config))
                       (emit-res (%preflight-hook id name args reg-emit))
                       (action (cdr (or (assq 'action emit-res) '(#f . continue))))
                       (active (pi-cfg-ref opt-config 'get-active-tools))
                      ) ;
                  (when (procedure? emit)
                    (emit 'tool_execution_start id name args)
                  ) ;when
                  (when (and (not (procedure? emit)) (equal? name "web_search"))
                    (%print-web-search-notice args)
                  ) ;when
                  (if
                    (or (eq? action 'block) (and active (not (member name (active)))))
                    (%settle-blocked call emit reg-emit id name args emit-res action)
                    (%preflight-ready call args emit-res)
                  ) ;if
                ) ;let*
              ) ;else
        ) ;cond
      ) ;let-values
    ) ;define

    (define (%reg-emit-of opt-config)
      (let ((r (pi-cfg-ref opt-config 'emit-extension-event)))
        (and (procedure? r) r)
      ) ;let
    ) ;define

    (define (%preflight-hook id name args reg-emit)
      (if reg-emit
        (reg-emit 'tool_call
          (list (cons 'id id) (cons 'name name) (cons 'tool name) (cons 'input args))
        ) ;reg-emit
        '((action . continue))
      ) ;if
    ) ;define

    (define (%print-web-search-notice args)
      (let ((q (pi-agent-assoc-val 'query "query" args ""))
            (p (if (defined? '*stderr*) *stderr* (current-error-port)))
           ) ;
        (when
          (and (string? q) (not (string-null? (string-trim-both q))))
          (display (string-append "Searching web: " q "...") p)
          (newline p)
        ) ;when
      ) ;let
    ) ;define

    (define (%settle-skipped call emit text)
      (let* ((id (%call-id call))
             (name (%call-name call))
             (tool-msg (pi-make-tool-result-msg id name text #t))
            ) ;
        (when (procedure? emit)
          (emit 'tool_execution_start id name '())
          (emit 'tool_execution_end id name (pi-tool-result text #t) #t)
        ) ;when
        (%preflight-entry call 'skipped '() (cons tool-msg #f))
      ) ;let*
    ) ;define

    (define (%settle-blocked call emit reg-emit id name args emit-res action)
      (let* ((block? (eq? action 'block))
             (reason
               (if block?
                 (cdr (or (assq 'reason emit-res) '(#f
                                                    . "Tool execution blocked by extension")))
                 "Tool is not active"
               ) ;if
             ) ;reason
             (term?
               (and block? (if (cdr (or (assq 'terminate emit-res) '(#f . #f))) #t #f))
             ) ;term?
             (tool-msg (pi-make-tool-result-msg id name reason #t))
            ) ;
        (when reg-emit
          (reg-emit 'tool_result
            (list (cons 'id id)
              (cons 'name name)
              (cons 'tool name)
              (cons 'input args)
              (cons 'result reason)
              (cons 'isError #t)
            ) ;list
          ) ;reg-emit
        ) ;when
        (when (procedure? emit)
          (emit 'tool_execution_end id name (%blocked-end-result reason term?) #t)
        ) ;when
        (%preflight-entry call 'blocked args (cons tool-msg term?))
      ) ;let*
    ) ;define

    (define (%blocked-end-result reason term?)
      (if term?
        (list
          (cons 'content (vector (list (cons 'type "text") (cons 'text reason))))
          (cons 'isError #t)
          (cons 'terminate #t)
        ) ;list
        (pi-tool-result reason #t)
      ) ;if
    ) ;define

    (define (%preflight-ready call args emit-res)
      (let* ((eff-payload
               (cdr (or (assq 'payload emit-res) (list (cons 'input args))))
             ) ;eff-payload
             (effective-args (cdr (or (assq 'input eff-payload) (cons 'input args))))
            ) ;
        (%preflight-entry call 'ready effective-args #f)
      ) ;let*
    ) ;define

    (define (%run-ready-entry entry emit timeout opt-config)
      (let* ((outcome (and (eq? (%entry-ref entry 'state) 'ready)
                        (%execute-ready-entry entry emit timeout opt-config)
                      ) ;and
             ) ;outcome
            ) ;
        (%settle-entry entry outcome emit opt-config)
      ) ;let*
    ) ;define

    (define* (pi-execute-one-tool-call-with-status call emit timeout (opt-config #f))
      (let* ((entry (%preflight-one-call call emit opt-config #f))
             (settled (%run-ready-entry entry emit timeout opt-config))
            ) ;
        (values (%commit-tool-msg (car settled) emit) (if (cdr settled) #t #f))
      ) ;let*
    ) ;define*

    (define* (pi-execute-one-tool-call call emit timeout (opt-config #f))
      (let-values (((msg _) (pi-execute-one-tool-call-with-status call emit timeout opt-config)))
        msg
      ) ;let-values
    ) ;define*

    ;; 批次是否整批串行：全局 tool-execution 为 sequential，或批次内
    ;; 任一工具定义声明 execution-mode 'sequential（如 questionnaire）
    (define (pi-batch-sequential? tool-calls opt-config)
      (or (eq? (pi-cfg-ref opt-config 'tool-execution 'parallel) 'sequential)
        (let ((resolver (pi-cfg-ref opt-config 'tool-resolver)))
          (and (procedure? resolver)
            (any (lambda (call) (%tool-sequential? resolver (%call-name call))) tool-calls)
            #t
          ) ;and
        ) ;let
      ) ;or
    ) ;define

    (define (%tool-sequential? resolver name)
      (let ((def (resolver name)))
        (and (pi-tool-definition? def)
          (eq? (pi-tool-definition-execution-mode def) 'sequential)
        ) ;and
      ) ;let
    ) ;define

    ;; 串行分发：preflight → 执行 → 落定 → 提交逐个交替，
    ;; 与引入并行前的单 let loop 语义一致
    (define (%run-batch-sequential tool-calls emit timeout opt-config)
      (let loop
        ((rest tool-calls) (acc '()) (batch-term? #f))
        (if (null? rest)
          (values (reverse acc) batch-term?)
          (let* ((entry (%preflight-one-call (car rest) emit opt-config batch-term?))
                 (settled (%run-ready-entry entry emit timeout opt-config))
                 (msg (%commit-tool-msg (car settled) emit))
                ) ;
            (loop (cdr rest) (cons msg acc) (or batch-term? (and (cdr settled) #t)))
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    ;; 并行分发（第一阶段：执行器暂为父进程内顺序执行，验证协议）：
    ;; preflight 按源顺序串行；执行中触发 abort 时未启动的调用落定为跳过；
    ;; end 事件按完成顺序即时发出，toolResult 消息整批落定后按源顺序提交
    (define (%run-batch-parallel tool-calls emit timeout opt-config)
      (let* ((entries (%preflight-batch tool-calls emit opt-config))
             (settled (%settle-batch entries emit timeout opt-config))
             (batch-term?
               (and (any (lambda (s) (cdr s)) settled) #t)
             ) ;batch-term?
            ) ;
        (values
          (map (lambda (s) (%commit-tool-msg (car s) emit)) settled)
          batch-term?
        ) ;values
      ) ;let*
    ) ;define

    (define (%preflight-batch tool-calls emit opt-config)
      (let loop
        ((rest tool-calls) (acc '()) (batch-term? #f))
        (if (null? rest)
          (reverse acc)
          (let ((entry (%preflight-one-call (car rest) emit opt-config batch-term?)))
            (loop (cdr rest)
              (cons entry acc)
              (or batch-term?
                (and (eq? (%entry-ref entry 'state) 'blocked)
                  (cdr (%entry-ref entry 'settled))
                  #t
                ) ;and
              ) ;or
            ) ;loop
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    ;; 执行 + 落定：ready 条目逐个执行并即时发 end 事件；
    ;; 执行前检测到 abort 时不启动工具，落定为中止错误结果
    (define (%settle-batch entries emit timeout opt-config)
      (map
        (lambda (entry)
          (if (and (eq? (%entry-ref entry 'state) 'ready) (pi-aborted?))
            (%settle-entry entry (%aborted-outcome entry) emit opt-config)
            (%run-ready-entry entry emit timeout opt-config)
          ) ;if
        ) ;lambda
        entries
      ) ;map
    ) ;define

    (define* (pi-execute-tool-calls-with-status tool-calls emit timeout (opt-config #f))
      (if (pi-batch-sequential? tool-calls opt-config)
        (%run-batch-sequential tool-calls emit timeout opt-config)
        (%run-batch-parallel tool-calls emit timeout opt-config)
      ) ;if
    ) ;define*

    (define* (pi-execute-tool-calls tool-calls emit timeout (opt-config #f))
      (let-values (((res _) (pi-execute-tool-calls-with-status tool-calls emit timeout opt-config))
                  ) ;
        res
      ) ;let-values
    ) ;define*

    (define (pi-fail-tool-calls-length tool-calls emit)
      (map
        (lambda (call)
          (let-values (((id name _args) (%tool-call-fields call)))
            (let ((tool-msg (pi-make-tool-result-msg id name
                              "Tool call skipped: model output truncated by token limit"
                              #t
                            ) ;pi-make-tool-result-msg
                  ) ;tool-msg
                 ) ;
              (when (procedure? emit)
                (emit 'message_start tool-msg)
                (emit 'message_end tool-msg)
              ) ;when
              tool-msg
            ) ;let
          ) ;let-values
        ) ;lambda
        tool-calls
      ) ;map
    ) ;define

    (define (pi-filter-tool-calls content)
      (filter (lambda (c) (pi-tool-call-block? (%maybe-json-block c)))
        (cond ((vector? content) (vector->list content))
              ((list? content) content)
              (else '())
        ) ;cond
      ) ;filter
    ) ;define

    (define (pi-extract-tool-result-blocks msgs count)
      (list->vector
        (map
          (lambda (raw)
            (let ((m (%maybe-json-msg raw)) (r? pi-tool-result-message?))
              (pi-tool-result-message (if (r? m)
                                        (pi-tool-result-message-tool-call-id m)
                                        (pi-agent-assoc-val 'toolCallId "toolCallId" m "")
                                      ) ;if
                (if (r? m)
                  (pi-tool-result-message-tool-name m)
                  (pi-agent-assoc-val 'toolName "toolName" m "")
                ) ;if
                (%to-block-list (if (r? m)
                                  (pi-tool-result-message-content m)
                                  (pi-agent-assoc-val 'content "content" m '())
                                ) ;if
                ) ;%to-block-list
                (if (r? m)
                  (pi-tool-result-message-is-error m)
                  (pi-agent-assoc-val 'isError "isError" m #f)
                ) ;if
                :details
                (if (r? m)
                  (pi-tool-result-message-details m)
                  (pi-agent-assoc-val 'details "details" m #f)
                ) ;if
              ) ;pi-tool-result-message
            ) ;let
          ) ;lambda
          (list-tail msgs (- (length msgs) count))
        ) ;map
      ) ;list->vector
    ) ;define

  ) ;begin
) ;define-library
