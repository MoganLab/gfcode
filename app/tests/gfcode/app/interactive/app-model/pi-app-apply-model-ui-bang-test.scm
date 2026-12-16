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
  (liii path)
  (liii tempfile)
  (liii pi ai models list)
  (liii pi code config user-models)
  (gfcode app interactive footer-model)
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

;; 从仅含身份字段的旧目录切换，验证状态栏不会沿用上一模型的能力。
(with-temp-dir
  (lambda (dir)
    (define app
      (make-pi-app
        :terminal               (make-virtual-terminal :width 80 :height 24)
        :default-thinking-level "medium"
      ) ;make-pi-app
    ) ;define
    (define (select-model provider id)
      (let ((root (path-join dir "models" provider)))
        (path-mkdir root :parents #t :exist-ok #t)
        (path-write-text (path-join root "model.json")
          (string-append "{\"id\":\"" id "\"}")
        ) ;path-write-text
        (pi-app-apply-model-ui! app
          (car
            (pi-usable-models
              (list (list provider (cons "models" (pi-user-provider-models dir provider))))
            ) ;pi-usable-models
          ) ;car
        ) ;pi-app-apply-model-ui!
        (pi-footer-model-label (pi-app-model app)
          (pi-app-thinking-level app)
          (pi-app-supports-thinking? app)
        ) ;pi-footer-model-label
      ) ;let
    ) ;define
    (check (select-model "minimax-cn" "MiniMax-M4") => "MiniMax-M4 • medium")
    (check (select-model "qwen-token-plan-cn" "qwen3.8-max")
      =>
      "qwen3.8-max • medium"
    ) ;check
    (check (select-model "qwen-token-plan-cn" "MiniMax-M4") => "MiniMax-M4")
    (check (select-model "minimax-cn" "MiniMax-M4") => "MiniMax-M4 • medium")
  ) ;lambda
) ;with-temp-dir

(check-report)
