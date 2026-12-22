;; model-select
;; model_select 阶段固定：执行中确认 /model 后清除临时覆盖并固定用户选择，
;; 后续 before_agent_start、进度更新与自动续轮不再用阶段默认链或规划前模型
;; 覆盖；阶段转换（退出或重新规划）重置固定。
;;
;; 语法
;; ----
;; (make-plan-session ctx flag)
;;
;; 参数
;; ----
;; ctx : extension-context
;; flag : boolean 是否以规划态启动。
;;
;; 返回值
;; ----
;; 执行中手动 /model 后页脚、下一次请求及自动续轮均使用所选模型；
;; 退出执行后阶段转换重置手动选择。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(let* ((chain-calls '())
       (model-calls '())
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () '("read")))
           (cons 'set-active-tools! (lambda args #t))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message! (lambda args #t))
           (cons 'set-request-chain!
             (lambda (id) (set! chain-calls (append chain-calls (list (list 'chain id)))))
           ) ;cons
           (cons 'set-request-model!
             (lambda (m) (set! model-calls (append model-calls (list (list 'model m)))))
           ) ;cons
           (cons 'get-request-model (lambda () '("stub" . "A")))
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) #t)
                ((custom) (and (equal? (car args) "questionnaire") #(0)))
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #f))
      ) ;
  ;; 进入规划态：正常 → planning，阶段切换重新选链（本测试无 config-dir，链为 #f，
  ;; 规划态下 set-model 仅清覆盖）
  (handler 'toggle "task")
  ;; 规划生成计划并决策执行：planning → executing，阶段切换恢复规划前模型 stub/A
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Do"))))
      ) ;cons
    ) ;list
  ) ;handler
  (check-true
    (and (member (list 'model '("stub" . "A")) model-calls) #t)
  ) ;check-true
  (set! model-calls '())
  ;; 执行阶段用户确认 /model：清除临时覆盖并固定为手动选择
  (handler 'model_select (list (cons 'provider "other") (cons 'model-id "B")))
  (check-true (and (member (list 'model #f) model-calls) #t))
  (set! model-calls '())
  ;; 后续 before_agent_start、turn_end/agent_end 与自动续轮不再恢复规划前模型，
  ;; 手动选择在该阶段内持续生效
  (handler 'before_agent_start (list (cons 'system-prompt "")))
  (handler 'agent_start '())
  (handler 'turn_end
    (list
      (cons 'message (pi-assistant-message (list (pi-text-block "[DONE:1]"))))
    ) ;list
  ) ;handler
  (handler 'agent_end
    (list
      (cons 'messages (list (pi-assistant-message (list (pi-text-block "[DONE:1]")))))
    ) ;list
  ) ;handler
  (check (member (list 'model '("stub" . "A")) model-calls) => #f)
  ;; 退出执行回到普通态：阶段转换重置手动选择（再次允许清覆盖）
  (handler 'turn_end
    (list
      (cons 'message (pi-assistant-message (list (pi-text-block "[DONE:2]"))))
    ) ;list
  ) ;handler
  (handler 'agent_end
    (list
      (cons 'messages (list (pi-assistant-message (list (pi-text-block "[DONE:2]")))))
    ) ;list
  ) ;handler
  (check-true (and (member (list 'model #f) model-calls) #t))
) ;let*

(check-report)
