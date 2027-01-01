;; pi-app-run
;; 忙时只读预览 Esc 隔离：预览只接收 Esc，不触发全局任务中止。
;;
;; 语法
;; ----
;; (pi-app-run app)
;;
;; 参数
;; ----
;; app 使用虚拟终端、可控队列；预览经 handle-extension-ui! 安装。
;;
;; 返回值
;; ----
;; 退出时返回 #t。忙时在可取消预览按 Esc 只关闭预览、不发 abort 信号；
;; 不可取消预览（Code Review）按 Esc 时预览保持打开、任务仍运行；
;; Review 修复选择菜单禁用 Esc 后，主循环忽略 Esc 且不触发全局 abort；
;; model 选择器在忙时按 Esc 只关闭选择器、不触发全局 abort，其余普通选择器不受影响。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (liii tui)
  (liii pi agent queue)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive app-plan-review)
  (gfcode app interactive app-todos)
  (gfcode app interactive model-selector)
  (gfcode app interactive run)
  (gfcode app interactive state)
) ;import
(check-set-mode! 'report-failed)

;; 忙时在普通可取消预览按 Esc：只关闭预览，不发 abort 信号，队列仍 busy
;;
;; 原写法把队列置 busy 却不提供能结算的 worker，Ctrl+D 退出路径在宽限期后
;; 调用默认 force-exit（emergency-exit 0）直接结束子进程，使 pi-app-run 后的
;; 断言、后续三个场景与 check-report 全部静默跳过（测试假性通过）。
;; 修复：注入不终止的 force-exit 保证断言必定执行；Esc 隔离在退出前单独验证
;; （不与退出清理自身的 abort 信号混在一起）；Ctrl+D 前先结算模拟任务，
;; 使退出清理不再发出 abort 信号，避免污染 abort 通道断言。
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (forced #f)
       (app (make-pi-app :terminal vt :handler (lambda (a m) #t)))
       (q (pi-app-queue app))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (pi-queue-set-busy! q)
  (handle-extension-ui! app 'preview "Release Notes" '("- fix"))
  (check-true (component? (pi-app-active-selector app)))
  ;; Esc 直接分发给预览组件：只关闭预览、不发 abort、不动队列
  (pi-app-handle-input! app 'escape)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! answers 'missing) => #f)
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
  (check-true (pi-queue-busy? q))
  ;; 结算模拟任务：队列回到 idle，退出清理不再发出 abort 信号
  (chan-send! (pi-app-event-chan app) '(agent_settled #f) 1000)
  ;; Ctrl+D 触发退出；注入不终止的 force-exit 以便子进程继续执行断言
  (virtual-terminal-push-key! vt 'ctrl-d)
  (check (pi-app-run app "" '() (lambda () (set! forced #t))) => #t)
  ;; 退出清理在队列已 idle 时不发 abort、也无需 force-exit
  (check-true (not forced))
) ;let*

;; 忙时在不可取消预览（Code Review）按 Esc：预览保持打开、任务仍运行、
;; 再按 Enter 关闭预览，全程不发 abort
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda (a m) #t)))
       (q (pi-app-queue app))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (pi-queue-set-busy! q)
  (handle-extension-ui! app
    'preview
    "Code Review · Enter 选择修复"
    '("finding")
  ) ;handle-extension-ui!
  (check-true (component? (pi-app-active-selector app)))
  ;; Esc 被预览忽略：预览仍在，未应答
  (pi-app-handle-input! app 'escape)
  (pi-app-handle-input! app 'ctrl-c)
  (check-true (component? (pi-app-active-selector app)))
  (check (chan-try-recv! answers 'missing) => 'missing)
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
  (check-true (pi-queue-busy? q))
  ;; Enter 关闭预览
  (pi-app-handle-input! app 'enter)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! answers 'missing) => #t)
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
  (check-true (pi-queue-busy? q))
  ;; 结算模拟任务：队列回到 idle，避免退出清理的 abort 信号污染断言
  (chan-send! (pi-app-event-chan app) '(agent_settled #f) 1000)
  (virtual-terminal-push-key! vt 'ctrl-d)
  ;; 注入不终止的 force-exit：避免退出清理结束子进程跳过后续场景与 check-report
  (check (pi-app-run app "" '() (lambda () #f)) => #t)
) ;let*

;; 忙时非预览选择器（如 thinking 选择器）按 Esc 仍触发全局中止（保持原行为）
(let* ((vt (make-virtual-terminal :width 100 :height 40))
       (app (make-pi-app :terminal vt :handler (lambda (a m) #t) :thinking-level "medium")
       ) ;app
       (q (pi-app-queue app))
      ) ;
  (pi-app-submit! app "/thinking")
  (check-true (component? (pi-app-active-selector app)))
  (pi-queue-set-busy! q)
  (virtual-terminal-push-key! vt 'escape)
  (virtual-terminal-push-key! vt 'ctrl-d)
  ;; 注入不终止的 force-exit：队列忙且无 worker 时，退出清理宽限期后
  ;; 会调用 force-exit，默认实现 emergency-exit 0 会直接结束子进程，
  ;; 跳过后续断言与本文件其余场景；这里用空实现保证断言必定执行
  (check (pi-app-run app "" '() (lambda () #f)) => #t)
  ;; 选择器已关闭
  (check (pi-app-active-selector app) => #f)
  ;; busy 时非预览选择器的 Esc 仍发送 abort 信号
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => 'abort)
) ;let*

;; 忙时 /model 选择器按 Esc：只关闭选择器，不发 abort 信号、不撤回排队消息
(let* ((vt (make-virtual-terminal :width 100 :height 40))
       (app (make-pi-app :terminal vt :handler (lambda (a m) #t)))
       (q (pi-app-queue app))
       (ed (pi-app-editor app))
      ) ;
  (pi-app-submit! app "/model")
  (check-true (model-selector? (pi-app-active-selector app)))
  (pi-queue-enqueue! q "queued-1")
  (pi-queue-set-busy! q)
  (virtual-terminal-push-key! vt 'escape)
  (virtual-terminal-push-key! vt 'ctrl-v)
  (virtual-terminal-push-key! vt 'ctrl-d)
  (check
    (pi-app-run app
      ""
      '()
      (lambda () #f)
      (lambda ()
        (check (pi-app-active-selector app) => #f)
        (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
        (check-false (pi-queue-cancelling? q))
        (check (pi-queue-length q) => 1)
        (check (editor-text ed) => "")
        (pi-queue-finish-task! q)
        #f
      ) ;lambda
    ) ;pi-app-run
    =>
    #t
  ) ;check
) ;let*

;; 忙时 /plan 回看预览忽略 Esc，Enter 进菜单，菜单 Esc 返回对话，全程不中止任务
(let* ((vt (make-virtual-terminal :width 100 :height 40))
       (app (make-pi-app :terminal vt :handler (lambda (a m) #t)))
       (q (pi-app-queue app))
      ) ;
  (pi-queue-set-busy! q)
  (%pi-app-plan-snapshot-set! app '("# 计划" "Plan:" "1. 步骤"))
  (pi-app-open-plan-review! app
    (list "# 计划" "Plan:" "1. 步骤")
    (lambda (choice) #t)
  ) ;pi-app-open-plan-review!
  (check-true (pi-app-plan-review-active? app))
  ;; 预览忽略 Esc/Ctrl+C
  (pi-app-handle-input! app 'escape)
  (pi-app-handle-input! app 'ctrl-c)
  (check-true (pi-app-plan-review-active? app))
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
  (check-true (pi-queue-busy? q))
  ;; Enter 进入菜单，Esc 返回对话（不中止任务）
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app 'escape)
  (check-false (pi-app-plan-review-active? app))
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
  (check-true (pi-queue-busy? q))
  ;; 结算模拟任务：队列回到 idle，避免退出清理的 abort 信号污染断言
  (chan-send! (pi-app-event-chan app) '(agent_settled #f) 1000)
  ;; 注入不终止的 force-exit：避免退出清理结束子进程跳过后续断言
  (virtual-terminal-push-key! vt 'ctrl-d)
  (check (pi-app-run app "" '() (lambda () #f)) => #t)
) ;let*

;; 忙时 /todos 完整清单预览：经主循环按 Esc 只关闭预览并返回对话，
;; 不发出 abort，队列保持 busy；后续 Esc 再触发全局中止验证隔离已解除。
(let* ((vt (make-virtual-terminal :width 100 :height 40))
       (app (make-pi-app :terminal vt :handler (lambda (a m) #t)))
       (q (pi-app-queue app))
      ) ;
  (pi-queue-set-busy! q)
  (pi-app-sync-todos-snapshot! app
    '(((id . 1) (title . "后台修复") (status . in-progress)))
  ) ;pi-app-sync-todos-snapshot!
  (pi-app-submit! app "/todos")
  (check-true (pi-app-todos-active? app))
  ;; busy 下预览组件直接消费 Esc：关闭预览、队列仍 busy、不发 abort
  (pi-app-handle-input! app 'escape)
  (check-false (pi-app-todos-active? app))
  (check-true (pi-queue-busy? q))
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
  ;; 主循环路径：重新打开预览后按 Esc 关闭，再按 ctrl-d 退出（先结算任务避免退出清理发 abort）
  (pi-app-submit! app "/todos")
  (check-true (pi-app-todos-active? app))
  (chan-send! (pi-app-event-chan app) '(agent_settled #f) 1000)
  (virtual-terminal-push-key! vt 'escape)
  (virtual-terminal-push-key! vt 'ctrl-d)
  (check (pi-app-run app "" '() (lambda () #f)) => #t)
  (check-false (pi-app-todos-active? app))
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
) ;let*

;; 忙时 Review 修复选择菜单：主循环拦截 Esc（含 busy 分支），不关闭菜单、不发 abort
(let* ((vt (make-virtual-terminal :width 100 :height 40))
       (app (make-pi-app :terminal vt :handler (lambda (a m) #t)))
       (q (pi-app-queue app))
       (reply (make-chan 1))
      ) ;
  (pi-queue-set-busy! q)
  (handle-extension-ui! app
    'select
    "选择如何处理审阅结果"
    '("不修复，结束审阅" "修复所有问题")
    '((escape . #f))
    reply
  ) ;handle-extension-ui!
  (check-true (extension-ui-escape-disabled? (pi-app-active-selector app)))
  (virtual-terminal-push-key! vt 'escape)
  (virtual-terminal-push-key! vt 'escape)
  (virtual-terminal-push-key! vt 'down)
  (virtual-terminal-push-key! vt 'enter)
  (chan-send! (pi-app-event-chan app) '(agent_settled #f) 1000)
  (virtual-terminal-push-key! vt 'ctrl-d)
  (check (pi-app-run app "" '() (lambda () #f)) => #t)
  (check (chan-recv! reply 1000 'missing) => "修复所有问题")
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
) ;let*

;; 忙时 Review 修复菜单带 escape-no-abort：Esc 由菜单消费（返回 #f 给后台），不触发全局 abort
(let* ((vt (make-virtual-terminal :width 100 :height 40))
       (app (make-pi-app :terminal vt :handler (lambda (a m) #t)))
       (q (pi-app-queue app))
       (reply (make-chan 1))
      ) ;
  (pi-queue-set-busy! q)
  (handle-extension-ui! app
    'select
    "选择如何处理审阅结果"
    '("不修复，结束审阅" "修复所有问题")
    '((escape-hint . "Esc back") (escape-no-abort . #t) (timeout . #f))
    reply
  ) ;handle-extension-ui!
  (check-true (extension-ui-escape-no-abort? (pi-app-active-selector app)))
  (check-false (extension-ui-escape-disabled? (pi-app-active-selector app)))
  (virtual-terminal-push-key! vt 'escape)
  (chan-send! (pi-app-event-chan app) '(agent_settled #f) 1000)
  (virtual-terminal-push-key! vt 'ctrl-d)
  (check (pi-app-run app "" '() (lambda () #f)) => #t)
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
) ;let*

(check-report)
