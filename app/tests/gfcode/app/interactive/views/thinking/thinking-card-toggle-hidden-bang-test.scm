;; thinking-card-toggle-hidden!
;; 鼠标点击切换思考卡片折叠状态。
;;
;; 语法
;; ----
;; (component-handle-mouse! card event)
;;
;; 参数
;; ----
;; card : component?
;; 思考卡片组件。
;; event : mouse-event?
;; 鼠标事件。
;;
;; 返回值
;; ----
;; boolean?
;; 左键点击切换状态并返回 #t；其他鼠标事件返回 #f。

(import (scheme base)
  (liii check)
  (liii string)
  (liii tui)
  (liii tui mouse)
  (gfcode app interactive views thinking)
) ;import

(check-set-mode! 'report-failed)

(let* ((card (make-thinking-card "private reasoning"))
       (left (make-mouse-event 'click 'left 0 0))
       (right (make-mouse-event 'click 'right 0 0))
      ) ;
  (check-true (component-handle-mouse! card left))
  (check-true (string-contains? (string-join (component-render card 40) "\n") "Thinking...")
  ) ;check-true
  (check-true (component-handle-mouse! card left))
  (check-true (string-contains? (string-join (component-render card 40) "\n")
                "private reasoning"
              ) ;string-contains?
  ) ;check-true
  (check-false (component-handle-mouse! card right))
) ;let*

(check-report)
