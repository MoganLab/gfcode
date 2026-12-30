;; extension-ui-install-selector!
;; 前台安装扩展 UI 选择器或预览组件。
;;
;; 语法
;; ----
;; (extension-ui-install-selector! app key title value answers options)
;; (extension-ui-install-selector! app key title value answers options reply-proc)
;;
;; 参数
;; ----
;; app : 交互应用；key : select/editor/preview；title/value : 标题与内容；
;; answers : 回答通道；options : 可选 alist，((escape . #f)) 禁用 Esc，
;; escape-hint 仅接受字符串或 #f，非法值在安装时抛出 type-error；
;; reply-proc : 可选回复函数，缺省为 extension-ui-reply!。
;;
;; 返回值
;; ----
;; 安装成功返回组件；选择项经 Enter 写入 answers。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui-selector)
) ;import
(check-set-mode! 'report-failed)

(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (answers (make-chan 1))
      ) ;
  (check-true
    (component? (extension-ui-install-selector! app
                  'select
                  "菜单"
                  '("a" "b")
                  answers
                  '((escape . #f))
                ) ;extension-ui-install-selector!
    ) ;component?
  ) ;check-true
  (check (extension-ui-escape-disabled? (pi-app-active-selector app)) => #t)
  (component-handle-input (pi-app-active-selector app) 'down)
  (component-handle-input (pi-app-active-selector app) 'escape)
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-recv! answers 1000 'missing) => "b")
) ;let*

(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (answers (make-chan 1))
       (custom-replies '())
       (custom-reply! (lambda (ch val) (set! custom-replies (cons val custom-replies)))
       ) ;custom-reply!
      ) ;
  (extension-ui-install-selector! app
    'select
    "自定义回复"
    '("x" "y")
    answers
    '()
    custom-reply!
  ) ;extension-ui-install-selector!
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check custom-replies => '("x"))
) ;let*

(check-report)
