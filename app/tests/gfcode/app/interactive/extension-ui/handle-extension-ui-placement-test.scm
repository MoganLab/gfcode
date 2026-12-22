;; handle-extension-ui! 可选 placement 与删除语义
;; widget 请求可携带可选 options alist，placement 决定渲染位置；
;; 传 #f 时无论是否带 placement 都彻底删除；plan-mode-preview 仍只写快照。
;;
;; 语法
;; ----
;; (handle-extension-ui! app key title value [options])
;;
;; 参数
;; ----
;; app：交互应用；key：select/editor/status/widget；title 为标题或键；
;; value 为选项、文本或 #f；options 为可选 alist，目前识别 (placement . aboveEditor)
;; 与 (placement . belowEditor)，其余 key 忽略 options。
;;
;; 返回值
;; ----
;; 通过通道发送选择或文本；取消为 #f。状态与组件按键覆盖，传 #f 移除。
;; 显式 placement 的 Widget 由渲染层归入上方/下方区域；缺省/未知仍为旧式布局。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive views theme)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

;; 1. 显式 placement 写入对应位置，分组查询可见
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (state (%pi-app-extension-ui app))
      ) ;
  (handle-extension-ui! app 'widget "top" '("t") '((placement . aboveEditor)))
  (handle-extension-ui! app 'widget "bot" '("b") '((placement . belowEditor)))
  (handle-extension-ui! app 'widget "old" '("l"))
  (check (extension-ui-state-widget-values state 'above) => '(("t")))
  (check (extension-ui-state-widget-values state 'below) => '(("b")))
  (check (extension-ui-state-widget-values state 'legacy) => '(("l")))
  ;; 兼容视图仍解包全部值
  (check (extension-ui-state-values state) => '(("t") ("b") ("l")))
) ;let*

;; 2. 同名 Widget 跨位置更新：旧位置不再返回
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (state (%pi-app-extension-ui app))
      ) ;
  (handle-extension-ui! app 'widget "todo" '("a") '((placement . aboveEditor)))
  (handle-extension-ui! app 'widget "todo" '("b") '((placement . belowEditor)))
  (check (extension-ui-state-widget-values state 'above) => '())
  (check (extension-ui-state-widget-values state 'below) => '(("b")))
) ;let*

;; 3. 传 #f 携带任意 placement 都彻底删除
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (state (%pi-app-extension-ui app))
      ) ;
  (handle-extension-ui! app 'widget "todo" '("x") '((placement . aboveEditor)))
  (handle-extension-ui! app 'widget "todo" #f '((placement . belowEditor)))
  (check (extension-ui-state-widget-values state 'above) => '())
  (check (extension-ui-state-widget-values state 'below) => '())
  (check (extension-ui-state-ref state 'widget "todo") => #f)
) ;let*

;; 4. plan-mode-preview 仍只写快照，不进入 Widget 状态，忽略 options
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (state (%pi-app-extension-ui app))
       (plan '("Plan:" "1. a"))
      ) ;
  (handle-extension-ui! app
    'widget
    "plan-mode-preview"
    plan
    '((placement . aboveEditor))
  ) ;handle-extension-ui!
  (check (%pi-app-plan-snapshot app) => plan)
  (check (extension-ui-state-widget-values state 'above) => '())
  (check (extension-ui-state-values state) => '())
  (handle-extension-ui! app 'widget "plan-mode-preview" #f)
  (check (%pi-app-plan-snapshot app) => #f)
) ;let*

;; 5. status 请求忽略 options，仍按原语义存储
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (state (%pi-app-extension-ui app))
      ) ;
  (handle-extension-ui! app 'status "ext" "ready" '((placement . aboveEditor)))
  (check (extension-ui-state-status-values state) => '("ready"))
  (check (extension-ui-state-widget-values state 'above) => '())
) ;let*

(check-report)
