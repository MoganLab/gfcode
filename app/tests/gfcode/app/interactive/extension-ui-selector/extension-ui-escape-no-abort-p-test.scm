;; extension-ui-escape-no-abort?
;; 判断前台组件是否为按 Esc 返回 #f 且不触发全局 abort 的扩展选择器。
;;
;; 语法
;; ----
;; (extension-ui-escape-no-abort? sel)
;;
;; 参数
;; ----
;; sel : 活动组件或 #f。
;;
;; 返回值
;; ----
;; 对带 ((escape-no-abort . #t)) 选项安装的 select/editor 返回 #t；
;; 普通选择器、禁用 Esc 的选择器或 #f 返回 #f。

(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (liii tui)
  (liii tui component)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)

(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
      (answers (make-chan 1))
     ) ;
  (check (extension-ui-escape-no-abort? #f) => #f)
  (check (extension-ui-escape-no-abort? (pi-app-editor app)) => #f)
  (handle-extension-ui! app 'select "普通" '("a" "b") answers)
  (check (extension-ui-escape-no-abort? (pi-app-active-selector app)) => #f)
  (pi-app-handle-input! app 'escape)
  (handle-extension-ui! app 'select "禁用 Esc" '("a") '((escape . #f)) answers)
  (check (extension-ui-escape-no-abort? (pi-app-active-selector app)) => #f)
  (pi-app-handle-input! app 'ctrl-c)
  (handle-extension-ui! app
    'select
    "选择如何处理审阅结果"
    '("不修复，结束审阅" "修复所有问题")
    '((escape-hint . "Esc back") (escape-no-abort . #t) (timeout . #f))
    answers
  ) ;handle-extension-ui!
  (let ((sel (pi-app-active-selector app)))
    (check-true (extension-ui-escape-no-abort? sel))
    (check-false (extension-ui-escape-disabled? sel))
    (check-true (any (lambda (l) (string-contains? l "Esc back")) (component-render sel 80))
    ) ;check-true
    (pi-app-handle-input! app 'escape)
    (check (chan-try-recv! answers 'missing) => #f)
    (check (pi-app-active-selector app) => #f)
    (check-false (extension-ui-escape-no-abort? #f))
  ) ;let
) ;let

(check-report)
