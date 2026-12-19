;; pi-app-apply-model-ui!
;; 应用指定的模型配置更新界面与相关状态（provider、model、footer 等）。
;;
;; 语法
;; ----
;; (pi-app-apply-model-ui! app model)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;; model : list?
;; 模型配置 alist，包含 provider、id 等键值对。
;;
;; 返回值
;; ----
;; unspecified

(import (scheme base)
  (liii check)
  (liii tui)
  (liii pi ai models remote minimax-cn)
  (liii pi ai models remote qwen-token-plan-cn)
  (liii pi ai models list)
  (gfcode app interactive footer-model)
  (gfcode app interactive footer)
  (gfcode app interactive app)
  (gfcode app interactive app-model)
) ;import

(check-set-mode! 'report-failed)

;; 1. 应用模型到 UI 状态
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
       (model '((provider . "anthropic")
                (id . "claude-3-5-sonnet")
                (reasoning . #t)))
      ) ;
  (pi-app-apply-model-ui! app model)
  (check (pi-app-provider app) => "anthropic")
  (check (pi-app-model app) => "claude-3-5-sonnet")
  (check-true (pi-app-supports-thinking? app))
) ;let*

;; 2. 应用不支持 reasoning 的模型
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
       (model '((provider . "google") (id . "gemini-flash") (reasoning . #f)))
      ) ;
  (pi-app-apply-model-ui! app model)
  (check (pi-app-provider app) => "google")
  (check (pi-app-model app) => "gemini-flash")
  (check-false (pi-app-supports-thinking? app))
) ;let*

;; 通过同步解码结果切换模型，验证状态栏不会沿用上一模型的能力。
(let ((app (make-pi-app
             :terminal (make-virtual-terminal :width 80 :height 24)
             :default-thinking-level "medium"
           ) ;make-pi-app
      ) ;app
      (minimax (%minimax-decode "{\"data\":[{\"id\":\"MiniMax-M4\",\"type\":\"model\"}]}")
      ) ;minimax
      (qwen (%qwen-decode "{\"object\":\"list\",\"data\":[{\"id\":\"qwen3.8-max\",\"object\":\"model\",\"owned_by\":\"system\"}]}"
            ) ;%qwen-decode
      ) ;qwen
     ) ;
  (define (select-model provider rows)
    (pi-app-apply-model-ui! app
      (car
        (pi-usable-models (list (list provider (cons "models" rows))))
      ) ;car
    ) ;pi-app-apply-model-ui!
    (pi-footer-model-label (pi-app-model app)
      (pi-app-thinking-level app)
      (pi-app-supports-thinking? app)
    ) ;pi-footer-model-label
  ) ;define
  (check (select-model "minimax-cn" minimax) => "MiniMax-M4 • medium")
  (check (select-model "qwen-token-plan-cn" qwen) => "qwen3.8-max • medium")
  (check
    (select-model "other" '((("id" . "MiniMax-M4"))))
    =>
    "MiniMax-M4"
  ) ;check
  (check (select-model "minimax-cn" minimax) => "MiniMax-M4 • medium")
) ;let

;; 3. 切换模型时同步页脚上下文窗口：从 262144 切到 1048576 后容量随之更新
(let* ((app (make-pi-app
              :terminal       (make-virtual-terminal :width 80 :height 24)
              :context-window 262144
            ) ;make-pi-app
       ) ;app
       (small '((provider . "kimi-coding")
                (id . "k3")
                (reasoning . #f)
                (contextWindow . 262144))
       ) ;small
       (big '((provider . "google")
              (id . "gemini-2.5-pro")
              (reasoning . #t)
              (contextWindow . 1048576))
       ) ;big
      ) ;
  (pi-app-apply-model-ui! app small)
  (check (pi-footer-context-window (pi-app-footer app)) => 262144)
  (pi-app-apply-model-ui! app big)
  (check (pi-footer-context-window (pi-app-footer app)) => 1048576)
) ;let*

;; 4. 模型缺少 contextWindow 时沿用页脚最近一次已知容量，不退化为 0
(let* ((app (make-pi-app
              :terminal       (make-virtual-terminal :width 80 :height 24)
              :context-window 1048576
            ) ;make-pi-app
       ) ;app
       (no-cw '((provider . "anthropic")
                (id . "claude-3-5-sonnet")
                (reasoning . #t)))
      ) ;
  (pi-app-apply-model-ui! app no-cw)
  (check (pi-footer-context-window (pi-app-footer app)) => 1048576)
) ;let*

(check-report)
