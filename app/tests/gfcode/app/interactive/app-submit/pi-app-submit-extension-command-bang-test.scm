;; pi-app-submit-extension-command!
;; 把已注册的 slash command 投递为 worker 的 extension_command job，不作为普通文本提交。
;;
;; 语法
;; ----
;; (pi-app-submit-extension-command! app command args)
;;
;; 参数
;; ----
;; app : pi-app?
;; 带自定义 handler 的测试应用。
;; command : extension-command-def?
;; 已注册的扩展命令定义。
;; args : string?
;; 命令原始参数。
;;
;; 返回值
;; ----
;; #t
;; 空闲时先发布界面上的普通模型选择，再向 jobs-chan 投递 (extension_command name args)、清空编辑器，
;; 并将队列转入 busy（后续消息排队、ESC 可中止）；
;; busy 时只提示，不投递命令。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii pi agent queue)
  (liii pi code core extensions)
  (gfcode app interactive app)
  (gfcode app interactive app-submit)
  (only (gfcode app interactive state) pi-app-request-selection-chan)
  (liii pi code core extension-result)
) ;import

(check-set-mode! 'report-failed)

(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (submitted #f)
       (app (make-pi-app :terminal vterm :handler (lambda (a m) (set! submitted m))))
       (command (make-extension-command-def "/probe"
                  "probe"
                  (lambda (args ctx) (make-review-no-files #f #f))
                ) ;make-extension-command-def
       ) ;command
      ) ;
  (pi-app-submit-extension-command! app command "--staged")
  (let ((job (chan-try-recv! (pi-app-jobs-chan app) #f)))
    (check (and job (car job)) => 'extension_command)
    (check (and job (cadr job)) => "/probe")
    (check (and job (caddr job)) => "--staged")
  ) ;let
  (let ((selection (chan-try-recv! (pi-app-request-selection-chan app) #f)))
    (check (car selection) => (pi-app-provider app))
    (check (cadr selection) => (pi-app-model app))
  ) ;let
  (check submitted => #f)
  (check (editor-text (pi-app-editor app)) => "")
  ;; 直投 job 后队列必须已转入 busy（无需手动 set）：
  ;; 否则后续消息会并发直投、ESC 无法中止、Working 动画不启动
  (check-true (pi-queue-busy? (pi-app-queue app)))
  ;; busy：只提示，不再投递
  (pi-app-submit-extension-command! app command "")
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-request-selection-chan app) #f) => #f)
  ;; 结算（agent_settled → finish-task）后恢复 idle，可再次提交
  (pi-queue-finish-task! (pi-app-queue app))
  (check-true (pi-queue-idle? (pi-app-queue app)))
) ;let*

(let ((app (make-pi-app
             :terminal (make-virtual-terminal :width 80 :height 24)
             :handler (lambda args (error 'unexpected "sent /compact to model"))
           ) ;make-pi-app
      ) ;app
     ) ;
  (pi-app-submit! app "/compact")
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => '(compact))
  (check-true (pi-queue-busy? (pi-app-queue app)))
  (pi-app-submit! app "/compact")
  (check-false (chan-try-recv! (pi-app-jobs-chan app) #f))
) ;let

;; jobs-chan 满导致投递超时返回 #f 时：不转 busy、恢复编辑器原文并提示失败
(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda args #t)
            ) ;make-pi-app
       ) ;app
       (jobs (pi-app-jobs-chan app))
      ) ;
  (editor-set-text! (pi-app-editor app) "draft text")
  (do ((i 0 (+ i 1)))
    ((= i 16))
    (chan-send! jobs i 10)
  ) ;do
  (pi-app-submit! app "/compact")
  (check-true (pi-queue-idle? (pi-app-queue app)))
  (check-false (pi-queue-busy? (pi-app-queue app)))
  (check (editor-text (pi-app-editor app)) => "draft text")
  ;; 异常路径（关闭通道）同样保持空闲并恢复原文
  (chan-close! jobs)
  (pi-app-submit! app "/compact")
  (check-true (pi-queue-idle? (pi-app-queue app)))
  (check (editor-text (pi-app-editor app)) => "draft text")
) ;let*

(check-report)
