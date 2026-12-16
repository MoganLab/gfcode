;; pi-app-refresh-thinking!
;; 重载当前模型的可选思考档。
;;
;; 语法
;; ----
;; (pi-app-refresh-thinking! app models [synced-provider] [login?])
;;
;; 参数
;; ----
;; app : pi-app? 会话。
;; models : list? 已解析的模型目录。
;; synced-provider : string? 本次同步的供应商，省略时使用当前供应商。
;; login? : boolean? 由成功登录触发时为 #t，默认 #f。
;;
;; 返回值
;; ----
;; 未指定。更新当前档位、可选档位与 worker 快照。

(import (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive app-model)
) ;import

(check-set-mode! 'report-failed)

(define app
  (make-pi-app
    :provider "p"
    :model    "m"
    :terminal (make-virtual-terminal :width 80 :height 24)
  ) ;make-pi-app
) ;define
(pi-app-refresh-thinking! app
  '(((provider . "p")
     (id . "m")
     (reasoning . #t)
     (thinking-levels "xhigh" "max")))
) ;pi-app-refresh-thinking!
(check (pi-app-available-thinking-levels app) => '("xhigh" "max"))
(check (pi-app-thinking-level app) => "xhigh")
(pi-app-refresh-thinking! app '())
(check (pi-app-thinking-level app) => #f)
(check (pi-app-available-thinking-levels app) => '())

;; 首次登录按本次同步的供应商选模，已有选择仍可用时不能切换。

(define catalog-app
  (make-pi-app
    :terminal     (make-virtual-terminal :width 80 :height 24)
    :handler      (lambda args #t)
    :bash-handler (lambda args #t)
  ) ;make-pi-app
) ;define

(define rows
  '(((provider . "deepseek") (id . "ds"))
    ((provider . "kimi-coding") (id . "k3")))
) ;define
(pi-app-refresh-thinking! catalog-app rows "kimi-coding")
(check (pi-app-provider catalog-app) => "kimi-coding")
(check (pi-app-model catalog-app) => "k3")
(pi-app-refresh-thinking! catalog-app rows "deepseek")
(check (pi-app-model catalog-app) => "k3")
(pi-app-refresh-thinking! catalog-app '() "kimi-coding")
(check (pi-app-model catalog-app) => "")
(check (pi-app-available-thinking-levels catalog-app) => '())

;; 登录按供应商选第一个可用模型，即使另一家有同名模型。

(define options
  '(((provider . "p") (id . "m"))
    ((provider . "google") (id . "m") (thinking-levels "high"))
    ((provider . "google") (id . "second")))
) ;define
(pi-app-refresh-thinking! app options "google" #t)
(check (pi-app-provider app) => "google")
(check (pi-app-model app) => "m")
(check (pi-app-thinking-level app) => "high")
;; 重登同一家时保留仍可用的选择。目标目录为空也保留原模型。
(pi-app-refresh-thinking! app (reverse options) "google" #t)
(check (pi-app-model app) => "m")
(pi-app-refresh-thinking! app options "kimi-coding" #t)
(check (pi-app-provider app) => "google")
(check (pi-app-model app) => "m")

(check-report)
