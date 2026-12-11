;; pi-app-refresh-thinking!
;; 重载当前模型的可选思考档。
;;
;; 语法
;; ----
;; (pi-app-refresh-thinking! app models)
;;
;; 参数
;; ----
;; app : pi-app? 会话。
;; models : list? 已解析的模型目录。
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

(check-report)
