;; extension-ui-queue-prune!
;; 按独立回答通道的关闭状态撤回请求，保留其他选择器和排队顺序。
;;
;; 语法
;; ----
;; (extension-ui-queue-prune! app)
;;
;; 参数
;; ----
;; app : pi-app 交互应用实例。
;;
;; 返回值
;; ----
;; 关闭了当前选择器时返回 #t，否则返回 #f。
(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-queue)
) ;import
(check-set-mode! 'report-failed)
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (first (make-chan 1))
       (second (make-chan 1))
       (last (make-chan 1))
      ) ;
  (handle-extension-ui! app 'select "first" '("a") first)
  (handle-extension-ui! app 'preview "Code Review" '("body") second)
  (handle-extension-ui! app 'select "last" '("b") last)
  (let ((sel (pi-app-active-selector app)))
    (chan-close! second)
    (check (extension-ui-queue-prune! app) => #f)
    (check-true (eq? sel (pi-app-active-selector app)))
  ) ;let
  (chan-close! first)
  (check (extension-ui-queue-prune! app) => #t)
  (check (extension-ui-queue-prune! app) => #f)
  (pi-app-handle-input! app 'enter)
  (check (chan-try-recv! last 'missing) => "b")
  (check (pi-app-active-selector app) => #f)
) ;let*

(check-report)
