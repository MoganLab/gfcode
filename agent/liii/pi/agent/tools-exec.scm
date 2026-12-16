;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 工具调用的执行与落定段（(liii pi agent tools) 的批次分发配套）：
;; preflight 通过的 ready 条目在此执行工具本身并落定结果事件；
;; blocked/skipped 条目已在 preflight 阶段落定，直接复用其 settled。
(define-library (liii pi agent tools-exec)
  (import (scheme base)
    (scheme time)
    (liii pi ai abort)
    (liii pi ai config runtime)
    (liii pi ai message)
    (liii pi ai tools result)
    (liii pi agent tools-shared)
  ) ;import
  (export %entry-ref %execute-ready-entry %exec-opts %settle-entry
    %settle-ready-outcome %commit-tool-msg %aborted-outcome %call-id %call-name
  ) ;export
  (begin

    (define (%entry-ref entry key)
      (cdr (assq key entry))
    ) ;define

    (define (%call-name call)
      (let-values (((_id name _args) (%tool-call-fields call)))
        name
      ) ;let-values
    ) ;define

    (define (%call-id call)
      (let-values (((id _name _args) (%tool-call-fields call)))
        id
      ) ;let-values
    ) ;define

    ;; 从 config 取工具执行器（由上层注入；缺失时返回占位错误结果）
    (define (%tool-executor opt-config)
      (let ((val (pi-cfg-ref opt-config 'execute-tool-call)))
        (or (and (procedure? val) val)
          (lambda (name . args) (pi-tool-result "execute-tool-call not configured" #t))
        ) ;or
      ) ;let
    ) ;define

    (define (%reg-emit-of opt-config)
      (let ((r (pi-cfg-ref opt-config 'emit-extension-event)))
        (and (procedure? r) r)
      ) ;let
    ) ;define

    ;; 执行阶段：只跑工具本身，不发事件；异常转为该调用的错误结果，
    ;; 不中断整批（对齐 pi #3084）。返回 (raw-res . duration-ms)
    (define (%execute-ready-entry entry emit timeout opt-config cwd)
      (let* ((call (%entry-ref entry 'call))
             (args (%entry-ref entry 'args))
             (started-at (current-jiffy))
             (raw-res
               (catch #t
                 (lambda ()
                   (apply (%tool-executor opt-config)
                     (%call-name call)
                     args
                     (%exec-opts call args emit timeout opt-config cwd)
                   ) ;apply
                 ) ;lambda
                 (lambda (tag . info) (pi-tool-result (%format-exec-error tag info) #t))
               ) ;catch
             ) ;raw-res
             (duration-ms
               (inexact->exact
                 (round
                   (* 1000.0 (/ (- (current-jiffy) started-at) (jiffies-per-second)))
                 ) ;round
               ) ;inexact->exact
             ) ;duration-ms
            ) ;
        (cons raw-res duration-ms)
      ) ;let*
    ) ;define

    (define (%format-exec-error tag info)
      (string-append (object->string tag) ": " (%format-error-info info))
    ) ;define

    (define (%exec-opts call args emit timeout opt-config cwd)
      (let* ((id (%call-id call))
             (name (%call-name call))
             (on-update (%make-on-update id name args emit))
             (gfsh? (and opt-config (pi-cfg-ref opt-config 'gfsh #f)))
            ) ;
        (append (list :timeout timeout)
          (if (equal? name "bash")
            (append (list :on-update on-update :check-abort pi-aborted?)
              (if gfsh? (list :gfsh? #t) '())
            ) ;append
            '()
          ) ;if
          (if (or (pair? opt-config) (pi-config? opt-config))
            (list :config opt-config)
            '()
          ) ;if
          (if cwd (list :cwd cwd) '())
        ) ;append
      ) ;let*
    ) ;define

    ;; on-update 闭包只捕获字符串 id/name 与 alist args，不捕获 call/entry，
    ;; 避免流式回调携带大对象
    (define (%make-on-update id name args emit)
      (lambda (text)
        (when (procedure? emit)
          (emit 'tool_execution_update id name args (pi-tool-result text #f))
        ) ;when
      ) ;lambda
    ) ;define

    ;; 落定阶段：ready 条目执行完成后发 tool_execution_end（UI 与扩展），
    ;; 不发 toolResult 消息；blocked/skipped 已在 preflight 落定，直接复用
    (define (%settle-entry entry outcome emit opt-config)
      (if (eq? (%entry-ref entry 'state) 'ready)
        (%settle-ready-outcome entry outcome emit opt-config)
        (%entry-ref entry 'settled)
      ) ;if
    ) ;define

    ;; 落定阶段兜底：畸形 outcome / 结果形状只降级该调用为错误结果，
    ;; 绝不中断整批（其余已落定结果必须保留）
    (define (%settle-ready-outcome entry outcome emit opt-config)
      (catch #t
        (lambda ()
          (%settle-executed entry
            outcome
            emit
            (%reg-emit-of opt-config)
            (%call-id (%entry-ref entry 'call))
            (%call-name (%entry-ref entry 'call))
          ) ;%settle-executed
        ) ;lambda
        (lambda (tag . info)
          (%settle-failed entry
            (string-append "Tool result settlement failed: "
              (object->string tag)
              ": "
              (%format-error-info info)
            ) ;string-append
            emit
            (%reg-emit-of opt-config)
          ) ;%settle-failed
        ) ;lambda
      ) ;catch
    ) ;define

    ;; 兜底取字段：entry / call 本身畸形时也不抛异常
    (define (%safe-entry-ref entry key default-val)
      (catch #t (lambda () (%entry-ref entry key)) (lambda (tag . info) default-val))
    ) ;define

    (define (%safe-call-field call getter)
      (catch #t (lambda () (getter call)) (lambda (tag . info) ""))
    ) ;define

    (define (%settle-failed entry text emit reg-emit)
      (let* ((call (%safe-entry-ref entry 'call #f))
             (args (%safe-entry-ref entry 'args '()))
             (id (%safe-call-field call %call-id))
             (name (%safe-call-field call %call-name))
             (tool-msg (pi-make-tool-result-msg id name text #t))
            ) ;
        ;; 事件为尽力而为：二次失败不再影响本批次
        (catch #t
          (lambda ()
            (when reg-emit
              (reg-emit 'tool_result
                (list (cons 'id id)
                  (cons 'name name)
                  (cons 'tool name)
                  (cons 'input args)
                  (cons 'result text)
                  (cons 'isError #t)
                ) ;list
              ) ;reg-emit
              (reg-emit 'tool_execution_end
                (list (cons 'id id)
                  (cons 'name name)
                  (cons 'input args)
                  (cons 'result text)
                  (cons 'isError #t)
                ) ;list
              ) ;reg-emit
            ) ;when
            (when (procedure? emit)
              (emit 'tool_execution_end id name (pi-tool-result text #t) #t 0)
            ) ;when
          ) ;lambda
          (lambda (tag . info) #f)
        ) ;catch
        (cons tool-msg #f)
      ) ;let*
    ) ;define

    ;; s7 的 assoc 要求对象是「元素全为 pair 的真列表」：非 alist 的 pair
    ;; （(1 2) / ("a" "b") / 点对）在落定阶段会抛 type-error 拖垮整批
    (define (%alist-shape? x)
      (and (pair? x) (list? x) (every pair? x))
    ) ;define

    ;; 归一化执行器返回值（#259）：自定义执行器 / 扩展工具 / 第三方
    ;; parallel-runner 可能返回裸字符串、#f、vector、非 alist 的 pair 等
    ;; 非结果对象形状，包成错误结果使该调用优雅降级，而非在落定阶段抛
    ;; type-error 拖垮整批（已落定结果丢失）
    (define (%normalize-raw-res raw-res)
      (cond ((pi-tool-result? raw-res) raw-res)
            ((pi-tool-result-message? raw-res) raw-res)
            ((%alist-shape? raw-res) raw-res)
            (else (pi-tool-result (string-append "Tool executor returned invalid result shape: "
                                    (object->string raw-res)
                                  ) ;string-append
                    #t
                  ) ;pi-tool-result
            ) ;else
      ) ;cond
    ) ;define

    ;; 扩展 / 第三方执行器可能把 isError 写成字符串 "false" 或符号 'false：
    ;; 这些值在 Scheme 里是真值，会把成功调用误标为错误。统一收敛为布尔，
    ;; 只有 #t / "true" / 'true 视为错误
    (define (%truthy? v)
      (cond ((eq? v #t) #t)
            ((string? v) (string=? v "true"))
            ((symbol? v) (eq? v 'true))
            (else #f)
      ) ;cond
    ) ;define

    (define (%settle-executed entry outcome emit reg-emit id name)
      (let* ((raw-res (%normalize-raw-res (car outcome)))
             (args (%entry-ref entry 'args))
             (is-err?
               (%truthy? (cond ((pi-tool-result? raw-res) (pi-tool-result-is-error raw-res))
                               ((pi-tool-result-message? raw-res) (pi-tool-result-message-is-error raw-res))
                               (else (pi-agent-assoc-val 'isError "isError" raw-res #f))
                         ) ;cond
               ) ;%truthy?
             ) ;is-err?
             (tool-msg
               (pi-make-tool-result-msg id
                 name
                 (%extract-tool-result-content-blocks raw-res)
                 is-err?
                 (cond ((pi-tool-result-message? raw-res) (pi-tool-result-message-details raw-res))
                       ((pair? raw-res) (pi-agent-assoc-val 'details "details" raw-res #f))
                       (else #f)
                 ) ;cond
               ) ;pi-make-tool-result-msg
             ) ;tool-msg
            ) ;
        (when reg-emit
          (reg-emit 'tool_result
            (list (cons 'id id)
              (cons 'name name)
              (cons 'tool name)
              (cons 'input args)
              (cons 'result (pi-extract-tool-result-text raw-res))
              (cons 'isError is-err?)
            ) ;list
          ) ;reg-emit
          ;; 执行结束事件：供 code-review 等扩展追踪成功的 write/edit；
          ;; 与 tool_result（执行前可拦截）不同，这里携带最终成功/失败状态
          (reg-emit 'tool_execution_end
            (list (cons 'id id)
              (cons 'name name)
              (cons 'input args)
              (cons 'result (pi-extract-tool-result-text raw-res))
              (cons 'isError is-err?)
            ) ;list
          ) ;reg-emit
        ) ;when
        (when (procedure? emit)
          (emit 'tool_execution_end id name raw-res is-err? (cdr outcome))
        ) ;when
        (cons tool-msg #f)
      ) ;let*
    ) ;define

    ;; 提交阶段：整批落定后按源顺序统一发 toolResult 消息
    (define (%commit-tool-msg msg emit)
      (when (procedure? emit)
        (emit 'message_start msg)
        (emit 'message_end msg)
      ) ;when
      msg
    ) ;define

    ;; 执行前检测到 abort：不启动工具，落定为中止错误结果
    (define (%aborted-outcome entry)
      (cons (pi-tool-result "Tool call aborted by user" #t) 0)
    ) ;define

  ) ;begin
) ;define-library
