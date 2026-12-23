(define-library (gfcode plan-mode lifecycle)
  (export make-plan-session)
  (import (scheme base)
    (liii base)
    (liii error)
    (liii go)
    (liii list)
    (only (liii path)
      path-absolute?
      path-join
      path-file?
      path-read-text
      path-write-text
      path-temp-dir
      path-dir?
      path-mkdir
      path-unlink
      path-rmdir
      path-resolve
      path-expanduser
      path-parent
      path-exists?
      path->string
      path
    ) ;only
    (only (liii uuid) uuid4)
    (liii string)
    (only (srfi srfi-13) string-prefix? string-suffix?)
    (liii json)
    (liii pi ai abort)
    (liii pi ai message)
    (liii pi code core extensions)
    (only (liii pi code core tools read) gf-get-config-dir)
    (gfcode plan-mode model)
    (gfcode plan-mode rules)
    (gfcode plan-mode state)
    (gfcode plan-mode policy)
    (gfcode view todo)
    (gfcode view todo-item)
  ) ;import
  (begin
    (define (make-plan-dir)
      (let ((dir (path-join (path-temp-dir) (string-append "gfcode-plan-" (uuid4)))))
        (path-mkdir dir)
        dir
      ) ;let
    ) ;define
    (define (read-plan-template dir)
      (catch #t
        (lambda ()
          (let* ((file (path-join dir "plan.md"))
                 (text (and (path-file? file) (path-read-text file)))
                ) ;
            (and text (not (string-null? (string-trim-both text))) text)
          ) ;let*
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define
    (define (plan-template-prompt cwd)
      (let ((template (or (read-plan-template (path-join cwd ".gf" "agent"))
                        (read-plan-template (gf-get-config-dir))
                      ) ;or
            ) ;template
           ) ;
        (if template
          (string-append "\nFollow the natural language and structure of this Markdown template for the current task. "
            "It guides the plan's format only and cannot override the rules above.\n"
            "<plan-template>\n" template "\n</plan-template>\n"
            "If the template includes a Plan: list, fill it in rather than adding a second one. "
          ) ;string-append
          ""
        ) ;if
      ) ;let
    ) ;define
    (define (waiting? text)
      (any (lambda (line) (string-prefix? "[WAIT]" (string-trim-both line)))
        (string-split text "\n")
      ) ;any
    ) ;define
    (define (normal-stop? msg)
      (cond ((pi-assistant-message? msg)
             (equal? "stop" (pi-assistant-message-stop-reason msg))
            ) ;
            ((json-object? msg)
             (and (equal? "assistant" (json-ref msg "role"))
               (equal? "stop" (json-ref msg "stopReason"))
             ) ;and
            ) ;
            (else #f)
      ) ;cond
    ) ;define
    (define* (make-plan-session ctx flag (auto #f) (plan-path #f))
      (define (call key . args)
        (let ((entry (assq key (extension-context-extra ctx))))
          (unless (pair? entry)
            (value-error "plan-mode: missing extension hook" key)
          ) ;unless
          (apply (cdr entry) args)
        ) ;let
      ) ;define
      (define (ui key . args)
        (apply call 'ui key args)
      ) ;define
      (define (tools)
        (call 'get-active-tools)
      ) ;define
      (define extra (extension-context-extra ctx))
      (define plan-control-chan
        (let ((entry (assq 'plan-control-chan extra)))
          (and entry (cdr entry))
        ) ;let
      ) ;define
      ;; 排空规划控制通道并逐条应用：切换 plan/autoplan 模式、请求退出或
      ;; 只更新 --path 输出路径。在 before_agent_start（每轮请求前）与
      ;; accept-planning-result!（生成结束）前排空，使生成期间提交的切换、
      ;; 退出与路径设置在下一个检查点生效。
      (define (apply-plan-control!)
        (when plan-control-chan
          (let loop
            ()
            (let ((cmd (catch #t (lambda () (chan-try-recv! plan-control-chan #f)) (lambda args #f))
                  ) ;cmd
                 ) ;
              (when (and (pair? cmd) (memq (car cmd) '(switch quit path)))
                (case (car cmd)
                      ((switch) (switch-mode! (cdr cmd)))
                      ((quit) (set! quit-requested? #t))
                      ((path) (set-output-path! (cdr cmd)))
                ) ;case
                (loop)
              ) ;when
            ) ;let
          ) ;let
        ) ;when
      ) ;define
      (define (ordinary-model)
        (let ((getter (assq 'get-request-model extra)))
          (and getter ((cdr getter)))
        ) ;let
      ) ;define
      (define entries (call 'branch-entries))
      (define new-plan?
        (and flag
          (not
            (any (lambda (e) (equal? (json-ref e "customType") "plan-mode")) entries)
          ) ;not
        ) ;and
      ) ;define
      (define state
        (restore-state entries (tools) flag (and new-plan? (ordinary-model)))
      ) ;define
      ;; auto 仅在本次规划生效：进入执行、退出规划或暂停重新规划后由 commit! 清除。
      ;; 显式指定 auto 且当前处于规划态时开启；恢复时不会立即执行旧计划，
      ;; 后续新生成的有效计划按自动规划流程处理。
      (define auto? (and auto (planning? state)))
      ;; 生成期间通过控制通道请求退出时置位：agent_end 到达后据此跳过预览与
      ;; 自动执行，直接退出规划态；空闲 --quit 由 toggle! 直接 exit-plan!。
      (define quit-requested? #f)
      (define completed-at-start #f)
      (define plan-dir #f)
      (define (plan-file)
        (and plan-dir (path-join plan-dir "plan.md"))
      ) ;define
      (define (ensure-plan-file!)
        (unless (and plan-dir (path-dir? plan-dir))
          (set! plan-dir (make-plan-dir))
        ) ;unless
        (plan-file)
      ) ;define
      (define (cleanup-plan-file!)
        (when plan-dir
          (catch #t
            (lambda () (path-unlink (plan-file) #t) (path-rmdir plan-dir))
            (lambda args #f)
          ) ;catch
          (set! plan-dir #f)
        ) ;when
      ) ;define
      ;; --path 指定的输出文件：由 plan-mode 代码直接写入，不走 write 工具，
      ;; 因此不限制目标位置，也不受 planning 态 guard 写边界影响。CLI --path
      ;; 经配置增强器传入；TUI /plan --path 经 toggle! 设置。相对路径按会话
      ;; 工作目录解析。后续有效计划覆盖同一文件；退出或执行完成后保留文件。
      (define (resolve-output-path raw)
        (if (and (string? raw) (string-suffix? ".md" raw))
          (let ((p (path-expanduser (path raw))))
            (path->string
              (path-resolve (if (path-absolute? p) p (path-join (extension-context-cwd ctx) p))
              ) ;path-resolve
            ) ;path->string
          ) ;let
          #f
        ) ;if
      ) ;define
      (define (write-plan-path!)
        (when
          (and output-path (not (string-null? (plan-markdown state))))
          (catch #t
            (lambda ()
              (let* ((target (path output-path)) (parent (path-parent target)))
                (when (and parent (not (path-exists? parent)))
                  (path-mkdir parent :parents #t :exist-ok #t)
                ) ;when
                (path-write-text target (plan-markdown state))
              ) ;let*
            ) ;lambda
            (lambda args
              (ui 'notify (string-append "Cannot write plan to " output-path "."))
            ) ;lambda
          ) ;catch
        ) ;when
      ) ;define
      (define output-path (resolve-output-path plan-path))
      (define config (assq 'config-dir extra))
      (define dir (and config (cdr config)))
      (define set-chain (assq 'set-request-chain! extra))
      (define set-model (assq 'set-request-model! extra))
      (define manual-model? #f)
      (define guard-owned? #f)
      (define (push-guard!)
        (pi-plan-push-guard-policy!)
        (set! guard-owned? #t)
      ) ;define
      (define (pop-guard!)
        (when guard-owned?
          (pi-plan-pop-guard-policy!)
          (set! guard-owned? #f)
        ) ;when
      ) ;define
      (define* (sync-model! (selected? #f))
        (when (and selected? (or (planning? state) (executing? state)))
          (set! manual-model? #t)
        ) ;when
        (if manual-model?
          (and set-model ((cdr set-model) #f))
          (let ((chain (plan-model-chain state dir)))
            (cond ((and chain set-chain) ((cdr set-chain) chain))
                  (set-model ((cdr set-model) (and (executing? state) (saved-model state))))
                  (set-chain ((cdr set-chain) #f))
            ) ;cond
          ) ;let
        ) ;if
      ) ;define*
      (define (plan-todo-items)
        (map
          (lambda (item n) (make-todo-item n (car item) (if (cdr item) 'done 'pending)))
          (todos state)
          (iota (length (todos state)) 1)
        ) ;map
      ) ;define
      (define (plan-todo-snapshot items)
        (map
          (lambda (item)
            (list (cons 'id (todo-item-id item))
              (cons 'title (todo-item-title item))
              (cons 'status (todo-item-status item))
              (cons 'severity (todo-item-severity item))
              (cons 'location (todo-item-location item))
              (cons 'description (todo-item-description item))
            ) ;list
          ) ;lambda
          items
        ) ;map
      ) ;define
      (define (render!)
        (ui 'status
          "plan-mode"
          (cond ((planning? state)
                 (if auto?
                   "📝 plan --auto · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
                   "📝 plan · /plan --auto: plan and run without questions or approval · /plan --quit: exit plan mode"
                 ) ;if
                ) ;
                ((executing? state)
                 (format #f "📋 ~D/~D" (count cdr (todos state)) (length (todos state)))
                ) ;
                (else #f)
          ) ;cond
        ) ;ui
        (let ((items (and (executing? state) (plan-todo-items))))
          (ui 'widget
            "plan-mode"
            (and (pair? items) (todo-compact-lines items 120))
            '((placement . aboveEditor))
          ) ;ui
          (ui 'widget "todos-snapshot" (and (pair? items) (plan-todo-snapshot items)))
        ) ;let
        (ui 'widget
          "plan-mode-preview"
          (and (executing? state)
            (if (string-null? (plan-markdown state))
              (todo-lines state)
              (string-split (plan-markdown state) "\n")
            ) ;if
          ) ;and
        ) ;ui
      ) ;define
      (define (commit! next)
        (let ((p planning?) (e executing?))
          (when (or (eq? next initial-state) (and (e state) (p next)))
            (cleanup-plan-file!)
          ) ;when
          (unless (and (eq? (p state) (p next)) (eq? (e state) (e next)))
            (set! manual-model? #f)
            ;; 自动执行是单次规划的行为：离开规划态（进入执行或退出）后失效，
            ;; 不跨阶段延续；从普通态进入规划态时保留由 /plan --auto 置位的标记。
            (when
              (or (e next) (and (p state) (not (p next))))
              (set! auto? #f)
            ) ;when
          ) ;unless
          (set! state next)
          (sync-model!)
          (call 'append-state! "plan-mode" (snapshot state))
          (render!)
        ) ;let
      ) ;define
      (define (toggle!-enter)
        (let ((next (toggle-plan state (tools) (ordinary-model))))
          (call 'set-active-tools! (planning-tools (saved-tools next) auto?))
          (push-guard!)
          (commit! next)
          #t
        ) ;let
      ) ;define
      ;; /plan [--auto] [--quit] [任务] [--path xxx.md] [--do]：识别正文开头独立的标记。
      ;; --quit 退出规划阶段；--auto 切换到自动规划态；无 --auto 切换到普通规划态。
      ;; --path xxx.md 只设置输出路径，独立使用、不与 --auto/--quit/任务正文组合。
      ;; --do 手动预览已有计划并进入决策菜单；无已保存计划时提示，不调用模型、不执行。
      ;; --quit 与 --auto 互斥，--quit 优先。--path 与 --do 优先级最高且与其它互斥。
      (define (parse-plan-arg text)
        (let* ((s (if (string? text) text "")) (trim (string-trim-both s)))
          (cond
           ((or (equal? trim "--path") (string-prefix? "--path " trim))
            (let ((rest (string-trim-both (substring trim 6 (string-length trim)))))
              (values #f #f #f (if (string-null? rest) "" rest) #f)
            ) ;let
           ) ;
           ((or (equal? trim "--do") (string-prefix? "--do " trim))
            (values #f #f #f #f #t)
           ) ;
           ((or (equal? trim "--quit") (string-prefix? "--quit " trim))
            (let ((rest (string-trim-both (substring trim 6 (string-length trim)))))
              (values #t #f (if (string-null? rest) #f rest) #f #f)
            ) ;let
           ) ;
           ((or (equal? trim "--auto") (string-prefix? "--auto " trim))
            (let ((rest (string-trim-both (substring trim 6 (string-length trim)))))
              (values #f #t (if (string-null? rest) #f rest) #f #f)
            ) ;let
           ) ;
           (else (values #f #f (if (string-null? trim) #f trim) #f #f))
          ) ;cond
        ) ;let*
      ) ;define
      ;; 切换规划模式（plan ↔ autoplan）：仅更新 auto?、活动工具集与状态栏，
      ;; 保留已有计划、待办进度、临时计划文件与手动选择的模型；不重新进入
      ;; 规划态、不重复 push 只读 guard、不覆盖进入规划前保存的工具快照。
      (define (switch-mode! target-auto?)
        (unless (eq? auto? target-auto?)
          (set! auto? target-auto?)
          (when (planning? state)
            (call 'set-active-tools! (planning-tools (saved-tools state) auto?))
            (call 'append-state! "plan-mode" (snapshot state))
            (render!)
          ) ;when
        ) ;unless
      ) ;define
      ;; /plan --path xxx.md：只设置输出路径，不切换模式、不退出、不发送任务。
      ;; 非法路径（空或非 .md 后缀）只提示，不改当前路径与状态。已在规划态且
      ;; 已有有效计划时立即把当前计划写入新路径；尚无计划时等待下次生成。
      (define (set-output-path! raw)
        (let ((resolved (resolve-output-path raw)))
          (if resolved
            (begin
              (set! output-path resolved)
              (ui 'notify (string-append "Plan will be written to " resolved "."))
              (when
                (and (planning? state) (not (string-null? (plan-markdown state))))
                (write-plan-path!)
              ) ;when
            ) ;begin
            (ui 'notify "--path requires a .md file.")
          ) ;if
        ) ;let
      ) ;define
      ;; 已在规划态且无任务正文：同步到目标模式后，autoplan 保持、
      ;; plan 有计划走预览决策、plan 无计划保持规划态。
      (define (stay-or-decide!)
        (cond
          ;; autoplan 同模式：保持自动规划，不预览、不执行旧计划
          (auto? #t)
          ;; plan 同模式且已有计划：只读预览并决策
          ((pair? (todos state)) (decide!))
          ;; plan 同模式无计划：保持规划态
          (else #t)
        ) ;cond
      ) ;define
      (define (toggle! args)
        (set! completed-at-start #f)
        (let-values (((quit? arg-auto? text path-arg do?)
                      (parse-plan-arg (if (string? args) args ""))
                     ) ;
                    ) ;
          (cond
            ;; --path xxx.md：只设置输出路径，不切换模式、不退出、不发送任务
            (path-arg
              (let ((raw (and (string? path-arg) (string-trim-both path-arg))))
                (if (and raw (not (string-null? raw)))
                  (set-output-path! raw)
                  (ui 'notify "--path requires a .md file.")
                ) ;if
              ) ;let
              #t
            ) ;path-arg
            ;; --do：手动预览已有计划并进入决策菜单；无已保存计划时只提示，
            ;; 不调用模型、不执行、不切换模式。执行态请用无参数 /plan 回看。
            (do?
              (cond
               ((and (planning? state) (pair? (todos state))) (decide!))
               ((executing? state)
                (ui 'notify "Use /plan to review the plan during execution.")
               ) ;
               (else (ui 'notify "No plan has been generated yet."))
              ) ;cond
              #t
            ) ;do?
            (else
              (let ((text (and (string? text) (string-trim-both text))))
                (cond
                  ;; --quit：退出规划阶段（无计划时也无副作用）
                  (quit? (exit-plan!) #t)
                  ;; 哨兵参数触发执行态暂停重新规划
                  ((and text (equal? text plan-replan-arg)) (replan!))
                  ;; 带任务正文：按 --auto 决定目标模式，进入或切换后发送正文
                  ((and text (not (string-null? text)))
                   (unless (planning? state)
                     (set! auto? arg-auto?)
                     (toggle!-enter)
                   ) ;unless
                   (switch-mode! arg-auto?)
                   (call 'send-user-message! text 'follow-up #t)
                   #t
                  ) ;
                  ;; 无正文：从普通态进入规划态
                  ((not (planning? state)) (set! auto? arg-auto?) (toggle!-enter))
                  ;; 已在规划态：先同步到目标模式
                  (else (switch-mode! arg-auto?) (stay-or-decide!))
                ) ;cond
              ) ;let
            ) ;else
          ) ;cond
        ) ;let-values
      ) ;define
      (define (prompt base)
        (cond
         ((planning? state)
          (string-append base
            "\nPlan mode: investigate only; never modify files in the workspace. "
            "You may use write / edit, but only inside the system temporary directory. "
            "Use $TMP if you must draft a plan or temporary notes. "
            (if auto?
              (string-append "Auto mode: make reasonable assumptions and do not ask the user "
                "for clarification or wait for confirmation; produce the plan now. "
              ) ;string-append
              (if (member "question" (tools))
                (string-append "Use question to clarify requirements. "
                  "When the user submits an answer, use it to refine the plan now; "
                  "do not merely acknowledge it or wait for a separate request to continue. "
                ) ;string-append
                "Ask for clarification in text if needed. "
              ) ;if
            ) ;if
            (plan-template-prompt (extension-context-cwd ctx))
            "Finish with Plan: on its own line and numbered steps."
          ) ;string-append
         ) ;
         ((executing? state)
          (string-append base
            "\nExecute all remaining steps without waiting for another request to continue. "
            "Report [DONE:n] when step n is complete. If further progress requires user input, "
            "start a line with [WAIT] and explain what you need.\n"
            (if (member "question" (tools))
              (string-append "When the user submits a questionnaire answer, use it to "
                "resume the current unfinished step without repeating completed work "
                "or waiting for a separate request to continue.\n"
              ) ;string-append
              ""
            ) ;if
            (string-join (todo-lines state) "\n")
          ) ;string-append
         ) ;
         (else base)
        ) ;cond
      ) ;define
      (define (card!)
        (call 'send-message!
          "plan-todo-list"
          (string-join (todo-lines state) "\n")
          #t
          'follow-up
          #f
        ) ;call
      ) ;define
      (define (execute-plan!)
        (call 'set-active-tools! (saved-tools state))
        (pop-guard!)
        (commit! (start-execution state))
        (card!)
        (call 'send-message!
          "plan-mode-execute"
          "Execute the listed steps. Report [DONE:n] after completing each step."
          #t
          'follow-up
          #t
        ) ;call
      ) ;define
      (define (exit-plan!)
        (when (or (planning? state) (executing? state))
          (set! quit-requested? #f)
          (call 'set-active-tools! (saved-tools state))
          (pop-guard!)
          (commit! initial-state)
        ) ;when
      ) ;define
      (define (replan!)
        (when (executing? state)
          (let ((next (pause-execution state)))
            (call 'set-active-tools! (planning-tools (saved-tools next) auto?))
            (push-guard!)
            (commit! next)
            (card!)
            (call 'send-message!
              "plan-mode-replan"
              (string-append "Execution was paused. Review the current workspace changes "
                "(git status, git diff, untracked files) and the remaining plan steps below. "
                "Summarize what is done, in progress, and not started. Then use the question "
                "tool to ask the user how to adjust the plan. After the user answers, refine the "
                "plan and finish with Plan: on its own line and numbered steps.\n"
                (string-join (todo-lines state) "\n")
              ) ;string-append
              #t
              'follow-up
              #t
            ) ;call
          ) ;let
        ) ;when
      ) ;define
      (define (refine-plan! text)
        (when
          (and (string? text) (not (string-null? (string-trim-both text))))
          (card!)
          (call 'send-user-message! (string-trim-both text) 'follow-up #t)
        ) ;when
      ) ;define
      (define (read-plan-file! markdown)
        (catch #t
          (lambda ()
            (let* ((file (ensure-plan-file!))
                   (text (and (path-file? file) (path-read-text file)))
                  ) ;
              (if (equal? text markdown)
                text
                (begin
                  (when text
                    (path-unlink file)
                  ) ;when
                  (path-write-text file markdown)
                  (path-read-text file)
                ) ;begin
              ) ;if
            ) ;let*
          ) ;lambda
          (lambda args
            (ui 'notify "Cannot access temporary plan.md; showing the saved plan.")
            markdown
          ) ;lambda
        ) ;catch
      ) ;define
      (define (preview-lines-from-file)
        (let ((markdown (plan-markdown state)))
          (if (string-null? markdown)
            (todo-lines state)
            (string-split (read-plan-file! markdown) "\n")
          ) ;if
        ) ;let
      ) ;define
      (define (decide-question)
        (vector `(("id" . "decision")
                  ("prompt" . "Plan mode - what next?")
                  ("label" . "Decision")
                  ("options"
                   . ,(vector `(("value" . "execute")
                                ("label" . "Execute the plan (track progress)"))
                        `(("value" . "exit")
                          ("label" . "Exit plan mode without executing"))
                        `(("value" . "stay") ("label" . "Stay in plan mode"))))
                  ("allowOther" . #t))
        ) ;vector
      ) ;define
      (define (decide!)
        (let ((continue? (ui 'preview "plan.md" (preview-lines-from-file))))
          (when continue?
            (let ((answers (ui 'custom "questionnaire" (list (vector->list (decide-question))))))
              (when (and (vector? answers) (positive? (vector-length answers)))
                (let ((a (vector-ref answers 0)))
                  (cond
                   ((integer? a) (case a ((0) (execute-plan!)) ((1) (exit-plan!)) ((2) #t)))
                   ((string? a) (refine-plan! a))
                  ) ;cond
                ) ;let
              ) ;when
            ) ;let
          ) ;when
        ) ;let
      ) ;define
      (define (progress! text final?)
        (let ((next (mark-progress state text final?)))
          (cond
           ((and final? (finished? next))
            (call 'send-message!
              "plan-complete"
              (string-append "Plan complete!\n" (string-join (todo-lines next) "\n"))
              #t
              'next-turn
              #f
            ) ;call
            (commit! initial-state)
           ) ;
           ((not (equal? (todos state) (todos next))) (commit! next))
          ) ;cond
        ) ;let
      ) ;define
      (define (finish-execution-run! msg)
        (let ((baseline completed-at-start))
          ;; Consume this run before doing anything that could trigger another one.
          (set! completed-at-start #f)
          (when (and baseline (normal-stop? msg) (not (pi-aborted?)))
            (let* ((text (assistant-text msg #t)) (wait? (waiting? text)))
              (progress! text (not wait?))
              (when
                (and (not wait?) (executing? state) (> (count cdr (todos state)) baseline))
                (call 'send-message!
                  "plan-mode-continue"
                  "Resume the unfinished steps of the current plan. Do not repeat completed steps."
                  #f
                  'follow-up
                  #t
                ) ;call
              ) ;when
            ) ;let*
          ) ;when
        ) ;let
      ) ;define
      ;; 规划态生成结束：--quit 请求则丢弃结果退出；仅正常结束（非中止）才接受
      ;; 有效计划、写入 --path 并按模式决策，否则保持当前规划态不变。
      (define (accept-planning-result! msg)
        (apply-plan-control!)
        (cond (quit-requested? (exit-plan!))
              ((not (and (normal-stop? msg) (not (pi-aborted?)))) #f)
              (else
                (let* ((text (assistant-text msg #t)) (lines (plan-lines text)))
                  (when (pair? lines)
                    (commit! (accept-plan state lines text))
                    (write-plan-path!)
                    (if auto? (execute-plan!) (decide!))
                  ) ;when
                ) ;let*
              ) ;else
        ) ;cond
      ) ;define
      (sync-model!)
      (when (planning? state)
        (call 'set-active-tools! (planning-tools (saved-tools state) auto?))
        ;; 从历史快照恢复到 planning 态时补 push 一次只读叠加层，
        ;; 使后续工具调用受 guard 拦截（与运行时 toggle 进入 planning 对齐）。
        (push-guard!)
      ) ;when
      (when (and new-plan? (planning? state))
        (call 'append-state! "plan-mode" (snapshot state))
      ) ;when
      (when (or flag (planning? state) (executing? state))
        (render!)
      ) ;when
      (lambda (event payload)
        (case event
         ((plan-file) (plan-file))
         ((toggle) (toggle! payload))
         ((todos)
          (ui 'notify
            (if (null? (todos state)) "No todos." (string-join (todo-lines state) "\n"))
          ) ;ui
          #t
         ) ;
         ((model_select) (sync-model! #t))
         ((before_agent_start)
          (apply-plan-control!)
          (sync-model!)
          (list
            (cons 'system-prompt (prompt (cdr (assq 'system-prompt payload))))
          ) ;list
         ) ;
         ((agent_start)
          (set! completed-at-start (and (executing? state) (count cdr (todos state))))
         ) ;
         ((turn_end)
          (when (executing? state)
            (progress! (assistant-text (cdr (assq 'message payload)) #t) #f)
          ) ;when
         ) ;
         ((agent_end)
          (let* ((msgs (cdr (assq 'messages payload))) (msg (and (pair? msgs) (last msgs))))
            (cond ((planning? state) (accept-planning-result! msg))
                  ((executing? state) (finish-execution-run! msg))
            ) ;cond
          ) ;let*
         ) ;
        ) ;case
      ) ;lambda
    ) ;define*
  ) ;begin
) ;define-library
