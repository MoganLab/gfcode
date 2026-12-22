;; pi-app-restore-model!
;; 恢复指定模型到 UI 与请求选择，清除页脚临时覆盖，不写持久化默认模型。
;;
;; 语法
;; ----
;; (pi-app-restore-model! app provider model-id)
;;
;; 参数
;; ----
;; app : pi-app?，应用实例。
;; provider : string?，目标供应商。
;; model-id : string?，目标模型 ID。
;;
;; 返回值
;; ----
;; 未指定返回值。页脚与 app 模型状态恢复到目标模型，request-selection-chan
;; 收到不带 model_select 标记的快照；若模型发生变化则投递一次 model_change
;; 会话状态任务。目标不在模型目录时仍更新基础 provider/model 状态。

(import (scheme base)
  (liii check)
  (liii go)
  (only (liii list) take)
  (liii string)
  (liii tui)
  (liii tui component)
  (gfcode app interactive app)
  (gfcode app interactive app-model)
  (gfcode app interactive footer)
  (only (gfcode app interactive state) pi-app-request-selection-chan)
) ;import

(check-set-mode! 'report-failed)

(define models
  '(((provider . "stub")
     (id . "A")
     (name . "A")
     (thinking-levels "off" "high")
     (reasoning . #t))
    ((provider . "other")
     (id . "B")
     (name . "B")
     (thinking-levels "off" "medium")
     (reasoning . #t)))
) ;define

(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 100 :height 30)
              :provider "stub"
              :model    "A"
              :models   models
            ) ;make-pi-app
       ) ;app
       (footer (pi-app-footer app))
      ) ;
  (pi-footer-set-model-override! footer "all-in-one" "best" #t)
  (pi-app-restore-model! app "other" "B")
  (check (pi-app-provider app) => "other")
  (check (pi-app-model app) => "B")
  (check (string-contains? (cadr (component-render footer 100)) "(other) B")
    =>
    #t
  ) ;check
  (check (string-contains? (cadr (component-render footer 100)) "best") => #f)
  (let ((sel (chan-try-recv! (pi-app-request-selection-chan app) #f)))
    (check (take sel 2) => '("other" "B"))
    (check (memq 'model_select sel) => #f)
  ) ;let
  (let ((job (chan-try-recv! (pi-app-jobs-chan app) #f)))
    (check (and (pair? job) (eq? (car job) 'session_state)) => #t)
  ) ;let
  (pi-app-restore-model! app "other" "B")
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
) ;let*

(let ((app (make-pi-app
             :terminal (make-virtual-terminal :width 80 :height 24)
             :provider "stub"
             :model    "A"
             :models   models
           ) ;make-pi-app
      ) ;app
     ) ;
  (pi-app-restore-model! app "unknown" "M")
  (check (pi-app-provider app) => "unknown")
  (check (pi-app-model app) => "M")
) ;let

(check-report)
