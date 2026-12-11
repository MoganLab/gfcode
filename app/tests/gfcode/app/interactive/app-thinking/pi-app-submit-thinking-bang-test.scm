;; pi-app-submit-thinking!
;; 处理 /thinking 命令，按参数直接设置思考等级或打开等级选择器。
;;
;; 语法
;; ----
;; (pi-app-submit-thinking! app text)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;; text : string?
;; 用户输入的完整 /thinking 命令文本。
;;
;; 返回值
;; ----
;; unspecified

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive app-thinking)
) ;import

(check-set-mode! 'report-failed)

;; 1. 带具体等级参数直接设置
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app
              :terminal                  vterm
              :supports-thinking         #t
              :available-thinking-levels '("medium" "high")
            ) ;make-pi-app
       ) ;app
      ) ;
  (pi-app-submit-thinking! app "/thinking high")
  (check (pi-app-thinking-level app) => "high")
  (check (editor-text (pi-app-editor app)) => "")
  ;; 显式修改 thinking 后发布当前 provider/model 的完整最新快照
  (check (chan-try-recv! (pi-app-request-selection-chan app) #f)
    =>
    '("deepseek" "deepseek-flash" "high" #t)
  ) ;check
) ;let*

;; 2. 无参数打开选择器
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm :supports-thinking #t))
      ) ;
  (pi-app-submit-thinking! app "/thinking")
  (check-true (and (pi-app-active-selector app) #t))
) ;let*

(let ((app (make-pi-app
             :terminal (make-virtual-terminal :width 80 :height 24)
             :available-thinking-levels '("medium")
           ) ;make-pi-app
      ) ;app
     ) ;
  (for-each
    (lambda (level)
      (pi-app-submit-thinking! app (string-append "/thinking " level))
      (check (pi-app-thinking-level app) => "medium")
      (check (chan-try-recv! (pi-app-request-selection-chan app) #f) => #f)
      (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
    ) ;lambda
    '("high" "xhigh" "max")
  ) ;for-each
) ;let

(check-report)
