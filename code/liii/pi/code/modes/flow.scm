;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code modes flow)
  (import (scheme base)
    (scheme process-context)
    (scheme write)
    (liii uuid)
    (liii pi ai time)
    (liii string)
    (liii list)
    (only (liii os) putenv)
    (liii path)
    (liii pi code cli args)
    (liii pi code config)
    (liii pi code session-state)
    (liii pi code core prompt)
    (liii pi code core session-manager)
    (liii pi code core session-name)
    (liii pi agent loop)
    (liii pi agent tools)
    (liii pi ai abort)
    (liii pi ai dispatch)
    (liii pi ai message)
    (liii pi ai types)
    (liii pi code event)
    (liii pi code core compaction session)
    (liii pi code core compaction flow)
    (liii pi code core session-projection)
    (liii pi code modes output)
    (liii pi code modes verbose)
    (liii pi code core extensions runtime)
    (liii pi code core session-entry)
    (liii pi code core extensions types)
    (liii pi code core extensions registry)
    (liii pi code core skills)
    (liii pi code all-in-one request)
  ) ;import
  (export prepare-system-prompt
    persist-initial-user-msg!
    run-agent-loop-with-timeout
    emit-json-event
    run-session-flow
    run-compact-flow
    ;; 导出仅为单测接缝：run-session-flow 内部总会 bind-extension-runtime
    ;; （runtime 的 %bind 无条件合并 extension-write / extension-saved?），
    ;; 无扩展运行时的回退分支在整轮流程里走不到，只能直接调用本函数覆盖。
    %persist-runtime!
  ) ;export
  (begin

    (define (%collect-custom-tool-info reg)
      (if (not (extension-registry? reg))
        '()
        (map
          (lambda (t)
            (list (extension-tool-def-name t)
              (cons 'snippet (extension-tool-def-snippet t))
              (cons 'guidelines (extension-tool-def-guidelines t))
            ) ;list
          ) ;lambda
          (extension-registry-tools-list reg)
        ) ;map
      ) ;if
    ) ;define

    ;; 会话总时长限制：CLI 参数优先，缺省回落 cfg，再缺省 0（不限制）
    (define (%resolve-session-timeout parsed cfg)
      (let ((st (pi-args-ref parsed 'session-timeout)))
        (if (number? st) st (pi-cfg-ref cfg 'session-timeout 0))
      ) ;let
    ) ;define

    (define* (prepare-system-prompt cfg parsed (skills #f))
      (let* ((cwd (path->string (path-cwd)))
             (sys-override (and (pi-args-ref parsed 'system-prompt)
                             (pi-resolve-prompt-input (pi-args-ref parsed 'system-prompt))
                           ) ;and
             ) ;sys-override
             (appends (map pi-resolve-prompt-input
                        (or (pi-args-ref parsed 'append-system-prompt) '())
                      ) ;map
             ) ;appends
             (reg (or (pi-cfg-ref cfg 'registry)
                    (current-extension-registry)
                    (default-extension-registry)
                  ) ;or
             ) ;reg
             (custom-info (%collect-custom-tool-info reg))
             (max-turns (or (pi-args-ref parsed 'max-turns) (pi-cfg-ref cfg 'max-turns 0)))
             (session-timeout (%resolve-session-timeout parsed cfg))
             ;; skills 未传入时自行加载（独立调用场景）；
             ;; 会话内由 run-session-flow 一次性加载后下传复用
             (skills
               (or skills
                 (if (pi-args-ref parsed 'no-skills #f)
                   '()
                   (pi-load-skills :skill-paths (pi-args-ref parsed 'skill-paths '()))
                 ) ;if
               ) ;or
             ) ;skills
            ) ;
        (pi-build-system-prompt (pi-cfg-ref cfg 'tools)
          cwd
          (pi-load-project-context cwd)
          sys-override
          appends
          custom-info
          session-timeout
          max-turns
          :skills   skills
          :add-dirs (pi-args-ref parsed 'add-dirs '())
        ) ;pi-build-system-prompt
      ) ;let*
    ) ;define*

    (define* (%system-prompt-for cfg parsed (skills #f))
      (let* ((base (prepare-system-prompt cfg parsed skills))
             (reg (or (pi-cfg-ref cfg 'registry)
                    (current-extension-registry)
                    (default-extension-registry)
                  ) ;or
             ) ;reg
            ) ;
        (lambda (tool-calls)
          (let ((injections (extension-registry-collect-prompt-injectors reg tool-calls)))
            (if (null? injections) base (string-join (cons base injections) "\n\n"))
          ) ;let
        ) ;lambda
      ) ;let*
    ) ;define*

    (define (persist-initial-user-msg! parsed sdir sfile init-msgs)
      (let ((old-history
              (if sdir
                (let ((source (resolve-resume-session-file parsed sdir)))
                  (if source (read-session-history source) '())
                ) ;let
                '()
              ) ;if
            ) ;old-history
           ) ;
        (persist-new-messages! sfile old-history init-msgs)
      ) ;let
    ) ;define

    ;; 构造请求分发过程：普通 Provider 与 all-in-one 的分发必须在每次请求时
    ;; 按本次 effective-cfg 动态判断，而不是在 run 启动时按初始 provider 固化，
    ;; 保证运行中在普通模型与 all-in-one 之间切换时仍进入正确适配器。
    ;; Agent 层的 prepare-request 钩子已在调用本 request-fn 前解析最新
    ;; effective-cfg 并作为 config 传入，此处只需按本次 provider 决定分发路径。
    (define (%make-request-dispatcher emit probe-fn request-fn)
      (lambda (provider config messages system-prompt tools on-event timeout)
        (if (equal? (pi-cfg-ref config 'provider) "all-in-one")
          ;; 把 agent emit 注入给请求适配器，用于上报实际节点
          (pi-all-in-one-request-stream provider
            (pi-cfg-set config 'emit emit)
            messages
            system-prompt
            tools
            on-event
            timeout
            probe-fn
            request-fn
          ) ;pi-all-in-one-request-stream
          (if request-fn
            (request-fn provider config messages system-prompt tools on-event timeout)
            (pi-request-provider-stream provider config messages system-prompt
              tools on-event timeout
            ) ;pi-request-provider-stream
          ) ;if
        ) ;if
      ) ;lambda
    ) ;define

    (define* (run-agent-loop-with-timeout cfg
               init-msgs
               system-prompt
               emit
               parsed
               (compaction #f)
               (emit-initial? #t)
               (probe-fn #f)
               (request-fn #f)
             ) ;run-agent-loop-with-timeout
      (let* ((timeout (pi-resolve-timeout parsed cfg))
             (max-turns (or (pi-args-ref parsed 'max-turns) (pi-cfg-ref cfg 'max-turns 0)))
             (session-timeout (%resolve-session-timeout parsed cfg))
            ) ;
        (run-agent-loop cfg
          init-msgs
          system-prompt
          emit
          timeout
          max-turns
          session-timeout
          compaction
          (%make-request-dispatcher emit probe-fn request-fn)
          emit-initial?
        ) ;run-agent-loop
      ) ;let*
    ) ;define*

    (define (emit-json-event ev-type . args)
      (let ((ev (pi-build-json-event ev-type args)))
        (when ev
          (display (pi-serialize-event ev))
          (newline)
        ) ;when
      ) ;let
    ) ;define

    ;; 恢复场景的上下文由投影入口统一产出（1205）；
    ;; 同时返回投影状态（1201-12），供恢复时合并会话记录的模型与思考等级
    (define* (%project-restore-context sfile (cfg '()))
      (let* ((pending ((pi-cfg-ref cfg 'extension-pending-ids (lambda () '()))))
             (leaf
              ((pi-cfg-ref cfg 'extension-leaf (lambda () (pi-cfg-ref cfg 'active-leaf))))
             ) ;leaf
             (entries (pi-read-session-entries sfile))
            ) ;
        ;; Keep parent links but suppress pending messages until delivery.
        (define (mask entry)
          (if
            (member (cdr (or (assoc "id" entry) '(id . #f))) pending)
            (cons '("type" . "custom") (remove (lambda (p) (equal? (car p) "type")) entry))
            entry
          ) ;if
        ) ;define
        (let-values (((msgs state diag)
                      (pi-build-session-projection (if (null? pending) entries (map mask entries))
                        leaf
                      ) ;pi-build-session-projection
                     ) ;
                    ) ;
          (%warn-projection-diagnostics diag)
          (values msgs state)
        ) ;let-values
      ) ;let*
    ) ;define*

    ;; 投影诊断非空时写 stderr，与压缩摘要输出通道一致，不吞掉降级原因
    (define (%warn-projection-diagnostics diag)
      (for-each
        (lambda (p)
          (let ((reason (cdr p)))
            (cond
             ((string? reason)
              (display-stderr (string-append "projection warning: " (symbol->string (car p)) ": " reason)
              ) ;display-stderr
             ) ;
             ((pair? reason)
              (display-stderr (string-append "projection warning: "
                                (symbol->string (car p))
                                ": skipped "
                                (number->string (length reason))
                                " unknown-type entries"
                              ) ;string-append
              ) ;display-stderr
             ) ;
             (else #f)
            ) ;cond
          ) ;let
        ) ;lambda
        (or diag '())
      ) ;for-each
    ) ;define

    ;; 落盘本回合新增消息：扩展运行时提供 extension-write 时走它（维护
    ;; leaf / 父链）；无扩展运行时（如 %settle-turn! 的只读子流程、手工
    ;; 构造的 cfg）时两个键缺失，pi-cfg-ref 返回 #f，直接调用会 type-error
    ;; 并丢掉本回合落盘。故对齐 compaction/flow.scm：先 procedure? 守卫，
    ;; 缺失时退回 persist-new-messages! 写 extension-file（#f 时不写）。
    (define (%persist-runtime! cfg messages)
      (let ((saved? (pi-cfg-ref cfg 'extension-saved? #f))
            (write (pi-cfg-ref cfg 'extension-write #f))
           ) ;
        (if (procedure? write)
          (for-each
            (lambda (msg)
              (unless (and (procedure? saved?) (saved? msg))
                (write (lambda (id parent ts) (pi-session-message-entry id parent ts msg)))
              ) ;unless
            ) ;lambda
            messages
          ) ;for-each
          (persist-new-messages! (pi-cfg-ref cfg 'extension-file #f) '() messages 0)
        ) ;if
      ) ;let
    ) ;define

    ;; 消息的 stop-reason（无则 #f）：兼容 record 与 JSON alist 两种形态；
    ;; toolResult/user 等 record 非 alist，不能对其调 assoc（type-error）
    (define (%msg-stop-reason msg)
      (cond ((pi-assistant-message? msg) (pi-assistant-message-stop-reason msg))
            ((pi-message? msg) #f)
            ((list? msg) (pi-agent-assoc-val 'stopReason "stopReason" msg #f))
            (else #f)
      ) ;cond
    ) ;define

    ;; 本轮是否被用户中止（ESC）：扩展 agent_end（如 TPS）
    ;; 只需内存 usage、不依赖落盘，可提前于 persist 触发，让 TPS 在 ESC 后尽快上屏
    ;; 而非等待会话落盘完成。注意 abort 后仍可能因扩展排队消息而续轮，
    ;; 提前触发期间的落盘顺序由 %settle-turn! 的写入闸门保证。
    ;; 两种中止形态：流式期间 ESC → 最后一条 assistant 的 stop-reason 为
    ;; "aborted"；工具执行期间 ESC → assistant 仍是 "toolUse"，其后跟着已产生
    ;; 的 toolResult（run-agent-loop 在轮边界探测到中止后直接返回，不补
    ;; aborted 消息），需结合 pi-aborted? 信号识别
    (define (%turn-aborted? msgs)
      (let ((sr
              (let loop
                ((rest (reverse msgs)))
                (cond ((null? rest) #f)
                      ((or (pi-assistant-message? (car rest))
                         (and (list? (car rest))
                           (equal? (pi-agent-assoc-val 'role "role" (car rest) #f) "assistant")
                         ) ;and
                       ) ;or
                       (%msg-stop-reason (car rest))
                      ) ;
                      (else (loop (cdr rest)))
                ) ;cond
              ) ;let
            ) ;sr
           ) ;
        (or (and (string? sr) (string=? sr "aborted"))
          (and (pi-aborted?) (string? sr) (string=? sr "toolUse"))
        ) ;or
      ) ;let
    ) ;define

    ;; 结算一轮：扩展 agent_end 与落盘的先后顺序。
    ;; abort（ESC）时扩展（如 TPS）只需内存 usage、不依赖落盘，可先于 persist
    ;; 触发以缩短 ESC → TPS 延迟；但 agent_end 钩子可能通过 ctx 追加会话条目
    ;; （send-message! / send-user-message! / append-state!），若本回合消息此时
    ;; 尚未落盘，扩展条目会插到它们之前，落盘链顺序与内存消息顺序不一致，
    ;; 恢复会话时回放顺序随之错乱。
    ;; 故提前触发期间给扩展写入装一道闸门：钩子一旦写会话，先把本回合消息落盘
    ;; 再放行扩展条目；只读钩子不受影响，仍然先于 persist 触发。
    ;; 运行时未提供闸门（无扩展运行时）时退回"先落盘再触发"的稳妥顺序。
    (define (%settle-turn! cfg res-msgs persisted-count aborted?)
      (let ((emit (pi-cfg-ref cfg 'emit-extension-event))
            (set-guard (pi-cfg-ref cfg 'extension-before-write-set!))
            (flushed? #f)
           ) ;
        ;; 幂等落盘：闸门重入（%persist-runtime! 自身也走 extension-write）时不再重复写
        (define (flush!)
          (unless flushed?
            (set! flushed? #t)
            (%persist-runtime! cfg (drop res-msgs persisted-count))
          ) ;unless
        ) ;define
        (define (emit-agent-end!)
          (when (procedure? emit)
            (emit 'agent_end (list (cons 'messages res-msgs)))
          ) ;when
        ) ;define
        (if (and aborted? (procedure? set-guard))
          (begin
            (set-guard flush!)
            (dynamic-wind (lambda () #t)
              emit-agent-end!
              (lambda () (set-guard #f) (flush!))
            ) ;dynamic-wind
          ) ;begin
          (begin
            (flush!)
            (emit-agent-end!)
          ) ;begin
        ) ;if
      ) ;let
    ) ;define

    (define (%with-request-model cfg parsed)
      (let ((prepare (pi-cfg-ref cfg 'prepare-request))
            (apply-model (pi-cfg-ref cfg 'extension-apply-chain))
           ) ;
        (pi-cfg-set cfg
          'prepare-request
          (lambda (base)
            (apply-model (if (procedure? prepare) (prepare base) base) parsed)
          ) ;lambda
        ) ;pi-cfg-set
      ) ;let
    ) ;define

    (define (%session-context parsed sfile sdir session-file-override cfg)
      ;; 会话文件覆盖（TUI worker 复用同一文件）时始终携带既有上下文；
      ;; 否则 --continue / --resume 时恢复历史
      ;; 返回 (values messages state)：state 供投影状态合并使用
      (if
        (and sfile
          (or session-file-override (and sdir (resolve-resume-session-file parsed sdir)))
        ) ;and
        (%project-restore-context sfile cfg)
        (values '() #f)
      ) ;if
    ) ;define

    ;; session-file（可选）：TUI 后台 worker 传入复用的会话文件，
    ;; 同一 TUI 运行内跨消息保持上下文连续（对齐 pi 单会话模型）
    (define* (run-session-flow parsed
               cfg
               initial-msg
               emit
               on-finish
               (session-file #f)
               (rest-msgs '())
               (emit-initial? #t)
             ) ;run-session-flow
      ;; 技能每会话只扫描加载一次，逐条消息复用同一份快照
      (let*-values (((skills)
                     (if (pi-args-ref parsed 'no-skills #f)
                       '()
                       (pi-load-skills :skill-paths (pi-args-ref parsed 'skill-paths '()))
                     ) ;if
                    ) ;
                    ((cwd) (path->string (path-cwd)))
                    ((sfile sdir)
                     (if session-file
                       (begin
                         (unless (path-exists? session-file)
                           (save-session-header! session-file (uuid4) (pi-iso-8601-utc-now) cwd)
                         ) ;unless
                         (values session-file #f)
                       ) ;begin
                       (setup-session-file-with-name parsed cfg cwd)
                     ) ;if
                    ) ;
                    ((cfg)
                     (pi-cfg-set cfg
                       'session-id
                       (if sfile (read-session-id sfile) (or (pi-cfg-ref cfg 'session-id) (uuid7)))
                     ) ;pi-cfg-set
                    ) ;
                    ((context session-state) (%session-context parsed sfile sdir session-file cfg))
                    ;; 恢复会话时先合并投影状态，保证首轮系统提示与请求使用同一份 cfg
                    ((cfg warnings) (pi-resolve-session-state cfg session-state parsed))
                    ((cfg) (bind-extension-runtime cfg sfile (pi-args-ref parsed 'add-dirs '())))
                    ((cfg) (%with-request-model cfg parsed))
                   ) ;
        ;; 把会话级 jobs 文件路径注入环境，供 gfsh sh-bg 将后台任务登记到
        ;; ~/.gf/agent/jobs/<date>_<session-id>/jobs.json（每个对话唯一，
        ;; 退出清理只处理本对话登记的进程，同 cwd 并发会话互不影响）。
        ;; jobs 登记是临时产物，放 gfcode 自己的 ~/.gf/agent 域，不混入
        ;; 会话历史 ~/.pi/agent/sessions/（那里只留 .jsonl）。
        ;; 无会话文件时退化为 ~/.gf/agent/jobs/jobs.json（共享）；都没有则
        ;; 不注入，gfsh 侧兜底 ~/.gf/shell/jobs/jobs.json。
        (let* ((jobs-root (path->string (path-join (pi-get-agent-dir) "jobs")))
               (job-file
                 (path->string
                   (if sfile
                     (path-join jobs-root (path-stem (path sfile)) "jobs.json")
                     (path-join jobs-root "jobs.json")
                   ) ;if
                 ) ;path->string
               ) ;job-file
              ) ;
          (putenv "GF_SESSION_JOBS_FILE" job-file)
        ) ;let*
        (define run-cfg (pi-cfg-set cfg 'defer-agent-end? #t))
        (for-each display-stderr warnings)
        (let ((prompts (append (if (string-null? initial-msg) '() (list initial-msg)) rest-msgs)
              ) ;prompts
             ) ;
          (when emit
            (emit 'session cwd)
          ) ;when
          (let ((state (vector context (length context)))
                (timeout (pi-resolve-timeout parsed cfg))
               ) ;
            (let loop
              ((remaining prompts) (current-msgs context) (follow? #f))
              (let* ((queued ((pi-cfg-ref cfg 'take-extension-initial) (and (not follow?) (pair? remaining)))
                     ) ;queued
                     (current-msgs (append current-msgs queued))
                     (next-msgs
                       (if (and (not follow?) (pair? remaining))
                         (append current-msgs (list (pi-user-message (car remaining))))
                         current-msgs
                       ) ;if
                     ) ;next-msgs
                    ) ;
                (when (pair? remaining)
                  (%persist-runtime! cfg (drop next-msgs (length current-msgs)))
                ) ;when
                (vector-set! state 0 next-msgs)
                (vector-set! state 1 (length next-msgs))
                (let* ((compaction (pi-make-compaction-option parsed cfg sfile state timeout emit))
                       (agent-msgs (run-agent-loop-with-timeout run-cfg
                                     next-msgs
                                     (%system-prompt-for cfg parsed skills)
                                     emit
                                     parsed
                                     compaction
                                     emit-initial?
                                     #f
                                     (pi-cfg-ref cfg 'request-fn)
                                   ) ;run-agent-loop-with-timeout
                       ) ;agent-msgs
                       (aborted? (%turn-aborted? agent-msgs))
                       ;; 与 pi 一致，在最终 assistant 响应后立即检查阈值。
                       ;; 工具调用后的续轮已由 agent loop 的请求前 compactor 覆盖。
                       (res-msgs (if aborted? agent-msgs (pi-maybe-compact compaction agent-msgs)))
                      ) ;
                  (%settle-turn! cfg res-msgs (vector-ref state 1) aborted?)
                  (let ((rest (if (and (not follow?) (pair? remaining)) (cdr remaining) remaining)))
                    (cond (((pi-cfg-ref cfg 'extension-trigger-pending?)) (loop rest res-msgs #t))
                          ((pair? rest) (loop rest res-msgs #f))
                          (else (on-finish res-msgs))
                    ) ;cond
                  ) ;let
                ) ;let*
              ) ;let*
            ) ;let
          ) ;let
        ) ;let
      ) ;let*-values
    ) ;define*

    (define* (run-compact-flow parsed cfg initial-msg emit (emit-initial? #t))
      (let* ((cwd (path->string (path-cwd)))
             (config-dir (pi-cfg-config-dir cfg))
             (sdir (resolve-session-dir parsed cfg cwd))
             (sfile (find-latest-session-file sdir))
             (has-prompt? (not (string-null? initial-msg)))
            ) ;
        (if (not sfile)
          (error 'compact-error (string-append "No session found to compact under " sdir))
          (let* ((settings (pi-load-compaction-settings config-dir))
                 (timeout (pi-resolve-timeout parsed cfg))
                 (result (pi-compact-session! cfg sfile settings timeout "manual"))
                 (line (pi-format-compaction-summary result "Compacted"))
                ) ;
            (display-stderr line)
            (if (not has-prompt?)
              (begin
                (display line)
                (newline)
                0
              ) ;begin
              ;; 压缩写入条目后重新投影，投影结果之后才追加本次用户消息
              (let* ((projection
                       (let-values (((p _st) (%project-restore-context sfile)))
                         p
                       ) ;let-values
                     ) ;projection
                     (init-msgs (append projection (list (pi-user-message initial-msg))))
                     (state (vector init-msgs (length init-msgs)))
                    ) ;
                (persist-new-messages! sfile projection init-msgs (length projection))
                (when emit
                  (emit 'session cwd)
                ) ;when
                (let* ((compaction (pi-make-compaction-option parsed cfg sfile state timeout emit))
                       ;; verbose 面向人类：投影回放历史对终端阅读无意义且可能
                       ;; 包含巨量历史文本，仅 JSON 协议模式需要完整初始回放
                       (res-msgs (run-agent-loop-with-timeout cfg
                                   init-msgs
                                   (%system-prompt-for cfg parsed)
                                   emit
                                   parsed
                                   compaction
                                   emit-initial?
                                 ) ;run-agent-loop-with-timeout
                       ) ;res-msgs
                      ) ;
                  (persist-new-messages! sfile (vector-ref state 0) res-msgs (vector-ref state 1))
                  (if (procedure? emit)
                    ;; 事件流模式（json/verbose）：过程已实时展示，仅结算退出码
                    (handle-verbose-result (and (pair? res-msgs) (car (reverse res-msgs))))
                    ;; print 模式：输出最终文本
                    (handle-print-result (and (pair? res-msgs) (car (reverse res-msgs))))
                  ) ;if
                ) ;let*
              ) ;let*
            ) ;if
          ) ;let*
        ) ;if
      ) ;let*
    ) ;define*

  ) ;begin
) ;define-library
