;; pi-app-run-selector-wheel
;; 选择框打开时，选项上的滚轮仅移动会话视口。
;;
;; 语法
;; ----
;; (pi-app-run app)
;;
;; 参数
;; ----
;; app：带有长会话和扩展选择框的交互应用。
;;
;; 返回值
;; ----
;; 退出时返回 #t；滚轮不改变选择，方向键和回车仍能选择并提交。
(import (scheme base)
  (liii check)
  (liii go)
  (liii list)
  (liii string)
  (liii tui)
  (liii tui component)
  (liii tui mouse)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive run)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)
(let* ((vt (make-virtual-terminal :width 90 :height 30))
       (app (make-pi-app :terminal vt))
       (sv (pi-app-scroll-view app))
      ) ;
  (do ((i 0 (+ i 1)))
    ((= i 40))
    (pi-app-add-user-message! app (format #f "Plan step ~D" i))
  ) ;do
  (handle-extension-ui! app
    'select
    "Plan mode - what next?"
    '("Execute" "Stay" "Refine")
  ) ;handle-extension-ui!
  (pi-app-handle-input! app 'down)
  (pi-app-render! app)
  (let* ((sel (pi-app-active-selector app))
         (bottom (scroll-view-offset sv))
         (stay-y
           (+ 1
             (list-index (lambda (line) (string-contains? line "Stay"))
               (alt-screen-lines (pi-app-screen app))
             ) ;list-index
           ) ;+
         ) ;stay-y
        ) ;
    ;; 用两个检查点分隔滚轮批次，在弹框仍打开时读取视口与实际高亮行。
    (%pi-app-active-selector-set! app
      (make-component
        :render (lambda (c w) (component-render sel w))
        :handle-input
        (lambda (c key)
          (case key
           ((after-up after-down)
            (check (scroll-view-offset sv) => (if (eq? key 'after-up) (- bottom 1) bottom))
            (check (any (lambda (line) (string-contains? line "→ Stay"))
                     (component-render sel 90)
                   ) ;any
              =>
              #t
            ) ;check
           ) ;
           (else (component-handle-input sel key))
          ) ;case
        ) ;lambda
      ) ;make-component
    ) ;%pi-app-active-selector-set!
    (for-each (lambda (key) (virtual-terminal-push-key! vt key))
      (list (make-mouse-event 'wheel-up 'none 5 stay-y)
        'after-up
        (make-mouse-event 'wheel-down 'none 5 stay-y)
        'after-down
        'down
        'enter
        'ctrl-d
      ) ;list
    ) ;for-each
    (check (pi-app-run app) => #t)
    (check (chan-try-recv! (extension-ui-state-answers (%pi-app-extension-ui app))
             'missing
           ) ;chan-try-recv!
      =>
      "Refine"
    ) ;check
  ) ;let*
) ;let*

(check-report)
