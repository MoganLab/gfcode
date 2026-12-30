;; handle-extension-ui! preview cancellable
;; plan.md 与 Code Review 预览不可取消（Esc/Ctrl+C 被忽略），其他预览未禁用 escape 时仍可取消。
;;
;; 语法
;; ----
;; (handle-extension-ui! app 'preview title lines)
;; (handle-extension-ui! app 'preview title lines options)
;;
;; 参数
;; ----
;; app：交互应用；title 为预览标题；lines 为已按行拆分的预览内容；options 为可选列表。
;;
;; 返回值
;; ----
;; #t；Enter 返回 #t。plan.md、Code Review 与带 ((escape . #f)) 的预览忽略 Esc/Ctrl+C，只能 Enter 继续；
;; 其他预览 Esc/ctrl-c 返回 #f 并关闭选择器。
;; 滚动、翻页与高度自适应见 handle-extension-ui-preview-test。
;; plan.md 标题与 Enter continue 使用品牌蓝；Code Review 的 Enter continue 使用品牌蓝，标题保持原配色。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii tui component)
  (liii string)
  (gfcode view theme)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" '("step"))
  (let ((rendered (component-render (pi-app-active-selector app) 60)))
    (check-true (any (lambda (l) (string-contains? l "\x1b;[38;2;54;180;229m\x1b;[1m plan.md"))
                  rendered
                ) ;any
    ) ;check-true
    (check-true
      (any (lambda (l)
             (string-contains? l
               (string-append "\x1b;[38;2;54;180;229m" "Enter continue" %fg-output)
             ) ;string-contains?
           ) ;lambda
        rendered
      ) ;any
    ) ;check-true
  ) ;let
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; Code Review 预览不可取消：Esc 与 Ctrl+C 被忽略，Enter 继续
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-ui! app
    'preview
    "Code Review · Enter 选择修复"
    '("finding")
  ) ;handle-extension-ui!
  (let* ((rendered (component-render (pi-app-active-selector app) 60))
         (title-line (find (lambda (l) (string-contains? l "Code Review ·")) rendered))
        ) ;
    (check-true (string-contains? title-line %fg-accent))
    (check-false (string-contains? title-line "38;2;54;180;229"))
    (check-true
      (any (lambda (l)
             (string-contains? l
               (string-append "\x1b;[38;2;54;180;229m" "Enter continue" %fg-output)
             ) ;string-contains?
           ) ;lambda
        rendered
      ) ;any
    ) ;check-true
  ) ;let*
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
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-ui! app 'preview "Release Notes" '("- fix"))
  (component-handle-input (pi-app-active-selector app) 'escape)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! answers 'missing) => #f)
) ;let*

;; 带 ((escape . #f)) 的其他预览不可取消：Esc 与 Ctrl+C 被忽略，Enter 继续
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-ui! app 'preview "Release Notes" '("- fix") '((escape . #f)))
  (check-true (extension-ui-escape-disabled? (pi-app-active-selector app)))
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

(check-report)
