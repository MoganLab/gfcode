;; extension-ui-escape-disabled?
;; 判断前台组件是否为禁用 Esc 的扩展选择器。
;;
;; 语法
;; ----
;; (extension-ui-escape-disabled? sel)
;;
;; 参数
;; ----
;; sel : 活动组件或 #f。
;;
;; 返回值
;; ----
;; 对 ((escape . #f)) 安装的 select 返回 #t，对普通组件或 #f 返回 #f。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-selector)
) ;import
(check-set-mode! 'report-failed)

(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check (extension-ui-escape-disabled? #f) => #f)
  (check (extension-ui-escape-disabled? (pi-app-editor app)) => #f)
  (handle-extension-ui! app 'select "普通" '("a") (make-chan 1))
  (check (extension-ui-escape-disabled? (pi-app-active-selector app)) => #f)
  (pi-app-handle-input! app 'escape)
  (handle-extension-ui! app
    'select
    "禁用 Esc"
    '("a")
    '((escape . #f))
    (make-chan 1)
  ) ;handle-extension-ui!
  (check-true (extension-ui-escape-disabled? (pi-app-active-selector app)))
  (pi-app-handle-input! app 'escape)
  (check-true (extension-ui-escape-disabled? (pi-app-active-selector app)))
) ;let

(check-report)
