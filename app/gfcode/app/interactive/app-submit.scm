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
    pi-app-try-plan-control!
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

    ;; 规划态状态栏文案非空时表示处于规划中（📝 plan / 📝 autoplan）。
    ;; 生成期间前台据此识别 /plan、/plan --auto、/plan --quit 并写入规划控制通道。
    (define (%pi-app-planning? app)
      (let ((entry (extension-ui-state-ref (%pi-app-extension-ui app) 'status "plan-mode"))
           ) ;
        (and entry (string? entry) (not (string-null? entry)))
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
    ;; 无 --auto -> (switch . #f)；--path xxx.md -> (path . "xxx.md")，
    ;; 独立使用，不与 --auto/--quit/任务正文组合；带任务正文时控制指令后随正文写入。
    ;; 返回 #t 表示已写入控制通道（已接管），#f 表示非规划态或未知，回退常规路径。
    ;; 单生产者（前台 UI 线程）通道补偿：撤回刚投递且未被消费的任务，
    ;; 其余元素按原顺序放回，保持剩余任务的 FIFO 顺序
    (define (%chan-retract! chan target)
      (let loop
        ((removed? #f) (kept '()))
        (let ((item (catch #t (lambda () (chan-try-recv! chan #f)) (lambda args #f))))
          (cond
           ((or (not item) (eof-object? item))
            (for-each (lambda (x) (chan-try-send! chan x)) (reverse kept))
            removed?
           ) ;
           ((and (not removed?) (equal? item target)) (loop #t kept))
           (else (loop removed? (cons item kept)))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    (define (%plan-path-control! app chan trim)
      (let* ((raw (string-trim (substring trim 6 (string-length trim))))
             (ok (and (not (string-null? raw))
                   (%plan-control-send! chan (cons 'path raw) "path")
                 ) ;and
             ) ;ok
            ) ;
        (cond ((string-null? raw) (pi-app-flash! app "--path requires a .md file."))
              (ok (pi-app-flash! app "Plan output path will be set after the current generation.")
              ) ;ok
              (else (pi-app-flash! app
                      "Plan control (path) could not be delivered; the channel may be closed."
                    ) ;pi-app-flash!
              ) ;else
        ) ;cond
        (editor-set-text! (pi-app-editor app) "")
      ) ;let*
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

    (define (%plan-switch-with-task! app chan fu task auto? fail-ed-text)
      (if (not (%plan-control-send! fu task "follow-up-task"))
        (begin
          (pi-app-flash! app
            "Plan task could not be delivered; the follow-up channel is full or closed."
          ) ;pi-app-flash!
          (editor-set-text! (pi-app-editor app) fail-ed-text)
        ) ;begin
        (if (%plan-control-send! chan (cons 'switch auto?) "switch")
          (begin
            (%pi-app-follow-up-pending-set! app
              (append (%pi-app-follow-up-pending app) (list task))
            ) ;%pi-app-follow-up-pending-set!
            (pi-app-flash! app
              (if auto?
                "Switching to autoplan; task queued as follow-up."
                "Switching to plan; task queued as follow-up."
              ) ;if
            ) ;pi-app-flash!
            (editor-set-text! (pi-app-editor app) "")
          ) ;begin
          (begin
            (%chan-retract! fu task)
            (pi-app-flash! app
              "Plan control (switch) could not be delivered; the channel may be closed."
            ) ;pi-app-flash!
            (editor-set-text! (pi-app-editor app) fail-ed-text)
          ) ;begin
        ) ;if
      ) ;if
    ) ;define

    (define (%plan-switch-control! app chan trim auto? fail-ed-text)
      (let ((task (if auto? (string-trim (substring trim 6 (string-length trim))) trim)))
        (cond
         ((string-null? task)
          (if (%plan-control-send! chan (cons 'switch auto?) "switch")
            (begin
              (pi-app-flash! app
                (if auto?
                  "Switching to autoplan after the current generation."
                  "Switching to plan after the current generation."
                ) ;if
              ) ;pi-app-flash!
              (editor-set-text! (pi-app-editor app) "")
            ) ;begin
            (begin
              (pi-app-flash! app
                "Plan control (switch) could not be delivered; the channel may be closed."
              ) ;pi-app-flash!
              (editor-set-text! (pi-app-editor app) fail-ed-text)
            ) ;begin
          ) ;if
         ) ;
         (else (%plan-switch-with-task! app
                 chan
                 (pi-app-follow-up-chan app)
                 task
                 auto?
                 fail-ed-text
               ) ;%plan-switch-with-task!
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-app-try-plan-control! app command args)
      (let ((name (extension-command-def-name command)))
        (and (or (equal? name "plan") (equal? name "/plan"))
          (%pi-app-planning? app)
          (pi-queue-busy? (pi-app-queue app))
          (let* ((trim (string-trim (if (string? args) args "")))
                 (path? (or (equal? trim "--path") (string-starts? trim "--path ")))
                 (quit? (and (not path?) (or (equal? trim "--quit") (string-starts? trim "--quit ")))
                 ) ;quit?
                 (auto? (and (not path?) (or (equal? trim "--auto") (string-starts? trim "--auto ")))
                 ) ;auto?
                 (orig-ed-text (editor-text (pi-app-editor app)))
                 (fail-ed-text (if (string-null? orig-ed-text) trim orig-ed-text))
                 (chan (pi-app-plan-control-chan app))
                ) ;
            (and chan
              (cond (path? (%plan-path-control! app chan trim))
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
