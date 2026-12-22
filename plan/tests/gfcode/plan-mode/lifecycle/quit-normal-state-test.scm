;; quit-normal-state
;; 普通态下执行 /plan --quit 应为无副作用的空操作，不修改活动工具，
;; 也不弹出其他功能压入的 guard 叠加层；规划态退出仍恢复本会话叠加层。
;;
;; 语法
;; ----
;; (handler 'toggle "--quit")
;;
;; 参数
;; ----
;; --quit : 退出规划命令参数。
;;
;; 返回值
;; ----
;; #t，普通态下不改变活动工具与 guard 叠加层。

(import (scheme base)
  (liii check)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
  (gfcode guard overlay)
) ;import
(check-set-mode! 'report-failed)

(define (make-context active state-calls)
  (make-extension-context
    :extra
    (list (cons 'branch-entries (lambda () '()))
      (cons 'get-active-tools (lambda () (car active)))
      (cons 'set-active-tools! (lambda (names) (set-car! active names)))
      (cons 'append-state!
        (lambda (key data) (set-car! state-calls (cons data (car state-calls))))
      ) ;cons
      (cons 'send-message! (lambda args #t))
      (cons 'send-user-message! (lambda args #t))
      (cons 'ui (lambda (key . args) #f))
    ) ;list
  ) ;make-extension-context
) ;define

(let ((active (list '("read" "bash" "edit"))) (state-calls (list '())))
  (sh-guard-push-rule-ids! '("block.bash.rm"))
  (dynamic-wind (lambda () #t)
    (lambda ()
      (let ((handler (make-plan-session (make-context active state-calls) #f)))
        (handler 'toggle "--quit")
      ) ;let
      (check (car active) => '("read" "bash" "edit"))
      (check (car state-calls) => '())
      (check (sh-guard-overlay-rule-ids) => '("block.bash.rm"))
    ) ;lambda
    (lambda () (sh-guard-pop-rule-ids!))
  ) ;dynamic-wind
) ;let

(let ((active (list '("read" "bash" "edit"))) (state-calls (list '())))
  (sh-guard-push-rule-ids! '("block.bash.rm"))
  (dynamic-wind (lambda () #t)
    (lambda ()
      (let ((handler (make-plan-session (make-context active state-calls) #f)))
        (handler 'toggle "")
        (check (sh-guard-overlay-rule-ids)
          =>
          '("block.edit.inside-workspace"
            "block.write.inside-workspace"
            "block.bash.rm")
        ) ;check
        (handler 'toggle "--quit")
        (check (sh-guard-overlay-rule-ids) => '("block.bash.rm"))
        (handler 'toggle "--quit")
        (check (sh-guard-overlay-rule-ids) => '("block.bash.rm"))
      ) ;let
      (check (car active) => '("read" "bash" "edit"))
    ) ;lambda
    (lambda () (sh-guard-pop-rule-ids!))
  ) ;dynamic-wind
) ;let

(check-report)
