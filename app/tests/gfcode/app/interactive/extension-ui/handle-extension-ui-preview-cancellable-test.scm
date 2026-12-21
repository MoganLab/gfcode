;; handle-extension-ui! preview cancellable
;; plan.md 与 Code Review 预览不可取消（Esc/Ctrl+C 被忽略），其他预览仍可取消。
;;
;; 语法
;; ----
;; (handle-extension-ui! app 'preview title lines)
;;
;; 参数
;; ----
;; app：交互应用；title 为预览标题；lines 为已按行拆分的预览内容。
;;
;; 返回值
;; ----
;; #t；Enter 返回 #t。plan.md 与 Code Review 预览忽略 Esc/Ctrl+C，只能 Enter 继续；
;; 其他预览 Esc/ctrl-c 返回 #f 并关闭选择器。
;; 滚动、翻页与高度自适应见 handle-extension-ui-preview-test。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii tui component)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)

;; Code Review 预览不可取消：Esc 与 Ctrl+C 被忽略，Enter 继续
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (vector-ref (%pi-app-extension-ui app) 0))
      ) ;
  (handle-extension-ui! app
    'preview
    "Code Review · Enter 选择修复"
    '("finding")
  ) ;handle-extension-ui!
  (component-handle-input (pi-app-active-selector app) 'escape)
  (check-true (component? (pi-app-active-selector app)))
  (check (chan-try-recv! answers 'missing) => 'missing)
  (component-handle-input (pi-app-active-selector app) 'ctrl-c)
  (check-true (component? (pi-app-active-selector app)))
  (check (chan-try-recv! answers 'missing) => 'missing)
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 其他预览仍可取消：Esc 返回 #f 并关闭选择器
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (vector-ref (%pi-app-extension-ui app) 0))
      ) ;
  (handle-extension-ui! app 'preview "Release Notes" '("- fix"))
  (component-handle-input (pi-app-active-selector app) 'escape)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! answers 'missing) => #f)
) ;let*

(check-report)
