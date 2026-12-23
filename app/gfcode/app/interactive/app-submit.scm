;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 编辑器输入变化：识别 bash 模式并联动边框颜色
(define-library (gfcode app interactive app-submit)
  (export %starts-with-char? %pi-app-editor-on-change pi-app-submit!
    pi-app-submit-initial! pi-parse-extension-command
    pi-find-app-extension-command pi-app-submit-extension-command!
    pi-app-try-plan-control! pi-app-try-review-control!
  ) ;export
  (import (scheme base)
    (liii string)
    (liii go)
    (liii tui)
    (liii pi agent queue)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui-state)
    (gfcode app interactive thinking)
    (gfcode app interactive bash)
    (gfcode app interactive app-completion)
    (gfcode app interactive app-model)
    (gfcode app interactive app-selection)
    (gfcode app interactive app-thinking)
    (gfcode app interactive app-session)
    (gfcode app interactive app-name)
    (gfcode app interactive app-resume)
    (gfcode app interactive app-config)
    (gfcode app interactive app-login)
    (gfcode app interactive app-exit)
    (gfcode app interactive app-plan-review)
    (gfcode app interactive app-todos)
    (gfcode app interactive app-view)
    (gfcode app interactive app-bash)
    (gfcode app interactive app-events)
    (gfcode app interactive review-control)
    (gfcode app interactive plan-control)
    (gfcode app interactive render)
    (gfcode app interactive working)
    (liii pi code core skills format)
    (liii pi code core extensions)
    (liii pi ai log)
  ) ;import
  (begin

    (define (%starts-with-char? s c)
      (and (> (string-length s) 0) (char=? (string-ref s 0) c))
    ) ;define

    (define (pi-parse-extension-command text)
      (if (not (%starts-with-char? text #\/))
        #f
        (let ((space (string-index text #\space)))
          (if space
            (cons (substring text 1 space)
              (string-trim (substring text (+ space 1) (string-length text)))
            ) ;cons
            (cons (substring text 1 (string-length text)) "")
          ) ;if
        ) ;let
      ) ;if
    ) ;define

    (define (pi-find-app-extension-command name)
      (or (find-extension-command (default-extension-registry) name)
        (find-extension-command (default-extension-registry) (string-append "/" name))
      ) ;or
    ) ;define

    ;; 规划态状态栏文案以 📝 开头时表示处于规划中（📝 plan / 📝 plan --auto）。
    ;; 执行态文案以 📋 开头（📋 plan --do i/n），此时后端 switch-mode! 不会切换
    ;; 模式，前台不应改写状态栏，故不识别为规划态、不接管 /plan 控制指令。
    ;; 生成期间前台据此识别 /plan、/plan --auto、/plan --quit 并写入规划控制通道。
    (define (%pi-app-planning? app)
      (let ((entry (extension-ui-state-ref (%pi-app-extension-ui app) 'status "plan-mode"))
           ) ;
        (and entry (string? entry) (string-starts? (string-trim-both entry) "📝"))
      ) ;let
    ) ;define

    ;; 向规划控制通道写入一条控制消息。
    ;; chan-try-send! 返回 #t 成功、#f 表示超时（通道满），在通道已关闭或
    ;; 类型错误时抛 value-error/type-error。任一失败都落盘日志并返回 #f，
    ;; 成功返回 #t。失败绝不静默吞掉。
    (define (%plan-control-send! chan message kind-label)
      (catch #t
        (lambda ()
          (let ((ok (chan-try-send! chan message)))
            (or ok
              (begin
                (pi-log-error! (string-append "plan-control " kind-label " not sent: channel full (timeout)")
                ) ;pi-log-error!
                #f
              ) ;begin
            ) ;or
          ) ;let
        ) ;lambda
        (lambda (tag . err)
          (pi-log-error! (string-append "plan-control " kind-label " not sent: " (symbol->string tag))
          ) ;pi-log-error!
          #f
        ) ;lambda
      ) ;catch
    ) ;define

    ;; 解析 /plan 参数为控制指令：--quit -> (quit)，--auto -> (switch . #t)，
    ;; 无 --auto -> (switch . #f)；带任务正文时控制指令后随正文写入。
    ;; 返回 #t 表示已写入控制通道（已接管），#f 表示非规划态或未知，回退常规路径。
    (define (%plan-task-deliver! app text)
      (let ((sent?
              (catch #t
                (lambda () (chan-send! (pi-app-follow-up-chan app) text 1000))
                (lambda (tag . err) #f)
              ) ;catch
            ) ;sent?
           ) ;
        (when sent?
          (%pi-app-follow-up-pending-set! app
            (append (%pi-app-follow-up-pending app) (list text))
          ) ;%pi-app-follow-up-pending-set!
        ) ;when
        sent?
      ) ;let
    ) ;define

    (define (%plan-quit-control! app chan)
      (if (%plan-control-send! chan '(quit) "quit")
        (pi-app-flash! app "Quitting plan mode after the current generation.")
        (pi-app-flash! app
          "Plan control (quit) could not be delivered; the channel may be closed."
        ) ;pi-app-flash!
      ) ;if
      (editor-set-text! (pi-app-editor app) "")
    ) ;define

    (define (%plan-switch-control! app chan trim auto? fail-ed-text)
      (let* ((task
               (if auto? (string-trim (substring trim 6 (string-length trim))) trim)
             ) ;task
             (ok (%plan-control-send! chan (cons 'switch auto?) "switch"))
            ) ;
        (cond ((not ok)
               (pi-app-flash! app
                 "Plan control (switch) could not be delivered; the channel may be closed."
               ) ;pi-app-flash!
               (editor-set-text! (pi-app-editor app) fail-ed-text)
              ) ;
              ((string-null? task)
               (pi-app-plan-control-switch! app auto?)
               (pi-app-flash! app
                 (if auto?
                   "Switching to autoplan after the current generation."
                   "Switching to plan after the current generation."
                 ) ;if
               ) ;pi-app-flash!
               (editor-set-text! (pi-app-editor app) "")
              ) ;
              ((%plan-task-deliver! app task)
               (pi-app-plan-control-switch! app auto?)
               (pi-app-flash! app
                 (if auto?
                   "Switching to autoplan; task queued as follow-up."
                   "Switching to plan; task queued as follow-up."
                 ) ;if
               ) ;pi-app-flash!
               (editor-set-text! (pi-app-editor app) "")
              ) ;
              (else (pi-app-flash! app
                      "Plan task could not be delivered; the follow-up channel may be closed."
                    ) ;pi-app-flash!
                (editor-set-text! (pi-app-editor app) fail-ed-text)
              ) ;else
        ) ;cond
      ) ;let*
    ) ;define

    (define (%plan-do-busy! app)
      (pi-app-flash! app
        "Wait for the current generation to finish before using /plan --do."
      ) ;pi-app-flash!
      (editor-set-text! (pi-app-editor app) "")
    ) ;define

    (define (pi-app-try-plan-control! app command args)
      (let ((name (extension-command-def-name command)))
        (and (or (equal? name "plan") (equal? name "/plan"))
          (%pi-app-planning? app)
          (pi-queue-busy? (pi-app-queue app))
          (let* ((trim (string-trim (if (string? args) args "")))
                 (do? (or (equal? trim "--do") (string-starts? trim "--do ")))
                 (quit? (or (equal? trim "--quit") (string-starts? trim "--quit ")))
                 (auto? (or (equal? trim "--auto") (string-starts? trim "--auto ")))
                 (orig-ed-text (editor-text (pi-app-editor app)))
                 (fail-ed-text (if (string-null? orig-ed-text) trim orig-ed-text))
                 (chan (pi-app-plan-control-chan app))
                ) ;
            (and (or do? chan)
              (cond (do? (%plan-do-busy! app))
                    (quit? (%plan-quit-control! app chan))
                    (else (%plan-switch-control! app chan trim auto? fail-ed-text))
              ) ;cond
              (pi-app-render! app)
              #t
            ) ;and
          ) ;let*
        ) ;and
      ) ;let
    ) ;define

    ;; Review 运行期间把 /review 与 /review --auto 解析为模式切换指令写入
    ;; Review 控制通道，不派发 worker、不作为普通消息注入、不发送中止信号。
    ;; interactive 在当前轮次审查决策点前排空应用，使切换在下一轮生效。
    ;; 仅在 Review 任务活动且队列忙碌时接管；带文件/标志参数或非 review
    ;; 命令不接管，交常规路径。无参 /review -> (switch . #f)，
    ;; /review --auto -> (switch . #t)；连续切换以最后一次为准。
    (define (pi-app-try-review-control! app command args)
      (let ((name (extension-command-def-name command)))
        (and (or (equal? name "review") (equal? name "/review"))
          (%pi-app-review-active? app)
          (pi-queue-busy? (pi-app-queue app))
          (let* ((trim (string-trim (if (string? args) args "")))
                 (auto? (equal? trim "--auto"))
                 (plain? (or (string-null? trim) auto?))
                 (chan (pi-app-review-control-chan app))
                ) ;
            (and chan
              plain?
              (if (%plan-control-send! chan (cons 'switch auto?) "review-control")
                (begin
                  (pi-app-review-control-switch! app auto?)
                  (pi-app-flash! app
                    (if auto? "Switched to auto review." "Switched to manual review.")
                  ) ;pi-app-flash!
                  (editor-set-text! (pi-app-editor app) "")
                  (pi-app-render! app)
                  #t
                ) ;begin
                (begin
                  (pi-app-flash! app
                    "Review mode switch could not be delivered; the channel may be closed."
                  ) ;pi-app-flash!
                  #t
                ) ;begin
              ) ;if
            ) ;and
          ) ;let*
        ) ;and
      ) ;let
    ) ;define

    (define (%submit-command! app label job)
      (let ((saved-text (editor-text (pi-app-editor app))))
        (cond
         ((not (pi-queue-idle? (pi-app-queue app)))
          (editor-set-text! (pi-app-editor app) "")
          (pi-app-flash! app "Wait for the current task before running a command.")
         ) ;
         (else (pi-app-add-user-message! app label)
           (let ((sent?
                   (catch #t
                     (lambda ()
                       ;; 通道不能序列化过程：只发送命令名，worker 侧从注册表重新解析 handler
                       (chan-try-recv! (pi-app-abort-chan app) #f)
                       (when (eq? (car job) 'extension_command)
                         (pi-app-publish-request-selection! app)
                       ) ;when
                       (chan-send! (pi-app-jobs-chan app) job 1000)
                     ) ;lambda
                     (lambda (tag . err) #f)
                   ) ;catch
                 ) ;sent?
                ) ;
             (if sent?
               ;; 直投 job 不经 dequeue 的原子转 busy：这里显式转入，
               ;; 保证后续消息排队而非并发直投、Working 动画启动、
               ;; ESC 能命中 busy 门控发出中止信号；结算由 worker 的
               ;; agent_settled 事件经 pi-queue-finish-task! 解除
               (begin
                 (editor-set-text! (pi-app-editor app) "")
                 (pi-queue-set-busy! (pi-app-queue app))
                 (working-reset! (pi-app-working app))
               ) ;begin
               (begin
                 (editor-set-text! (pi-app-editor app) saved-text)
                 (pi-app-flash! app "Failed to start command.")
               ) ;begin
             ) ;if
           ) ;let
         ) ;else
        ) ;cond
      ) ;let
      (pi-app-render! app)
      #t
    ) ;define

    (define (pi-app-submit-extension-command! app command args)
      (let ((name (extension-command-def-name command)))
        (%submit-command! app
          (string-append (if (string-starts? name "/") "" "/")
            name
            (if (string-null? args) "" (string-append " " args))
          ) ;string-append
          (list 'extension_command name args)
        ) ;%submit-command!
      ) ;let
    ) ;define

    ;; 启动初始消息：按顺序提交，保证接在恢复的历史之后
    (define (pi-app-submit-initial! app initial-msg rest-msgs)
      (unless (string-null? initial-msg)
        (pi-app-submit! app initial-msg)
      ) ;unless
      (for-each (lambda (msg) (pi-app-submit! app msg)) rest-msgs)
    ) ;define

    ;; bash 模式边框联动（对齐 pi onChange + updateEditorBorderColor）：
    ;; 文本（去前导空白后）以 ! 开头 → 绿色；否则恢复当前 thinking 级别颜色
    ;; 补全由编辑器行与逻辑光标决定；bash 边框仍按整段输入更新。
    (define (%pi-app-editor-on-change app ed text)
      (let ((bash? (%starts-with-char? (string-trim-left text) #\!)))
        (completion-update! app ed 'natural)
        (%pi-app-bash-mode?-set! app bash?)
        (editor-set-border-color! ed
          (if bash?
            pi-bash-border-color
            (pi-thinking-border-color (pi-app-thinking-level app))
          ) ;if
        ) ;editor-set-border-color!
      ) ;let
    ) ;define

    ;; 用户提交：/model 切换模型；/session 展示统计；/name 管理名称；
    ;; /resume 恢复历史会话；! 前缀执行 bash；其余消息按运行状态路由：
    ;; 空闲 → 等待队列（现有调度）；busy → steering（默认，回车）
    ;; 或 follow-up（:mode 'follow-up，alt+enter）注入运行中/下一轮任务
    (define* (pi-app-submit! app text (mode 'auto))
      (let* ((clean-text (string-trim text))
             ;; /skill: 展开与菜单展示共用 enable-skill-commands 门控
             (clean (if (and (pi-app-enable-skill-commands? app) (string-starts? clean-text "/skill:"))
                      (expand-skill-command clean-text (pi-app-skills app))
                      clean-text
                    ) ;if
             ) ;clean
            ) ;
        (unless (string-null? clean)
          (cond ((pi-app-model-command? clean) (pi-app-submit-model! app clean))
                ((pi-app-thinking-command? clean) (pi-app-submit-thinking! app clean))
                ((string=? clean "/compact") (%submit-command! app clean '(compact)))
                ((pi-app-session-command? clean) (pi-app-submit-session! app))
                ((pi-app-name-command? clean) (pi-app-submit-name! app clean))
                ((pi-app-resume-command? clean) (pi-app-submit-resume! app clean))
                ((pi-app-config-command? clean) (pi-app-submit-config! app))
                ((pi-app-login-command? clean) (pi-app-submit-login! app clean))
                ((pi-app-exit-command? clean) (pi-app-submit-exit! app))
                ((pi-app-view-command? clean) (pi-app-submit-view! app clean) #t)
                ((and (equal? clean "/todos") (pi-app-try-todos! app "/todos" "")) #t)
                ((and (%starts-with-char? clean #\/)
                   (let* ((parsed-command (pi-parse-extension-command clean))
                          (command (and parsed-command (pi-find-app-extension-command (car parsed-command)))
                          ) ;command
                         ) ;
                     (and command
                       (or (pi-app-try-todos! app command (cdr parsed-command))
                         (pi-app-try-plan-review! app command (cdr parsed-command))
                         (pi-app-try-plan-control! app command (cdr parsed-command))
                         (pi-app-try-review-control! app command (cdr parsed-command))
                         (pi-app-submit-extension-command! app command (cdr parsed-command))
                       ) ;or
                     ) ;and
                   ) ;let*
                 ) ;and
                 #t
                ) ;
                (else
                  ;; bash 模式：!cmd 直接经 bash 执行（对齐 pi 的 !/!! 前缀行为）；
                  ;; 命令为空（仅 "!" 或 "!!"）时回退为普通消息提交（对齐 pi 的 fall-through）
                  (let* ((bang? (%starts-with-char? clean #\!))
                         (excluded? (and bang? (> (string-length clean) 1) (char=? (string-ref clean 1) #\!))
                         ) ;excluded?
                         (cmd-start (if excluded? 2 1))
                         (command
                           (and bang?
                             (not (string-null? (string-trim (substring clean cmd-start))))
                             (string-trim (substring clean cmd-start))
                           ) ;and
                         ) ;command
                        ) ;
                    (if command
                      (pi-app-run-bash! app command :excluded? excluded?)
                      (let ((q (pi-app-queue app)) (ed (pi-app-editor app)))
                        (cond
                          ;; busy：按模式注入运行中任务（steering / follow-up）
                          ((pi-queue-busy? q)
                           (if (eq? mode 'follow-up)
                             (pi-app-queue-follow-up! app clean)
                             (pi-app-queue-steering! app clean)
                           ) ;if
                           (editor-set-text! ed "")
                           ;; 发送新消息时把对话记录拉回末尾（恢复 follow），
                           ;; 否则用户停留在历史位置会看不到自己的新消息
                           (pi-app-scroll-bottom! app)
                           (pi-app-render! app)
                          ) ;
                          ;; 空闲：进入等待队列，沿用现有调度路径
                          (else (pi-queue-enqueue! q clean)
                            (editor-set-text! ed "")
                            (pi-app-scroll-bottom! app)
                            (pi-app-drain-queue! app)
                          ) ;else
                        ) ;cond
                      ) ;let
                    ) ;if
                  ) ;let*
                ) ;else
          ) ;cond
        ) ;unless
      ) ;let*
    ) ;define*

  ) ;begin
) ;define-library
