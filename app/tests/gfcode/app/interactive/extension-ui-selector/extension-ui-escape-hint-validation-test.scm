;; extension-ui 选择器 escape-hint 类型校验
;; 验证 escape-hint 仅接受字符串或 #f，非法值在安装边界被拒绝而不中断事件循环。
;;
;; 语法
;; ----
;; (extension-ui-install-selector! app key title value answers options)
;; (handle-extension-ui! app key title value . rest)
;;
;; 参数
;; ----
;; options : 可选 alist，其中 escape-hint 仅接受 string 或 #f。
;;
;; 返回值
;; ----
;; 全部断言通过。非法 escape-hint 在 extension-ui-install-selector! 抛 type-error；
;; 经 handle-extension-ui! 请求时不向事件循环抛出异常，并回传 #f 终止该 UI 请求。

(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-selector)
) ;import

(check-set-mode! 'report-failed)

;; 直接安装非法 escape-hint 抛 type-error 且不挂载组件
(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check-catch 'type-error
    (extension-ui-install-selector! app
      'select
      "菜单"
      '("a" "b")
      (make-chan 1)
      '((escape-hint . #t))
    ) ;extension-ui-install-selector!
  ) ;check-catch
  (check (pi-app-active-selector app) => #f)
  (check-catch 'type-error
    (extension-ui-install-selector! app
      'select
      "菜单"
      '("a" "b")
      (make-chan 1)
      '((escape-hint . 123))
    ) ;extension-ui-install-selector!
  ) ;check-catch
  (check (pi-app-active-selector app) => #f)
) ;let

;; 合法字符串与 #f 正常安装
(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check-true
    (component? (extension-ui-install-selector! app
                  'select
                  "菜单"
                  '("a" "b")
                  (make-chan 1)
                  '((escape-hint . "Esc back") (escape-no-abort . #t))
                ) ;extension-ui-install-selector!
    ) ;component?
  ) ;check-true
  (check-true (any (lambda (l) (string-contains? l "Esc back"))
                (component-render (pi-app-active-selector app) 80)
              ) ;any
  ) ;check-true
  (pi-app-handle-input! app 'ctrl-c)
  (check-true
    (component? (extension-ui-install-selector! app
                  'select
                  "菜单"
                  '("a" "b")
                  (make-chan 1)
                  '((escape-hint . #f))
                ) ;extension-ui-install-selector!
    ) ;component?
  ) ;check-true
  (check-true (component? (pi-app-active-selector app)))
) ;let

;; 请求边界（handle-extension-ui!）捕获非法值并回传 #f，不中断事件循环
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (reply (make-chan 2))
      ) ;
  (handle-extension-ui! app
    'select
    "菜单"
    '("a" "b")
    reply
    '((escape-hint . #t))
  ) ;handle-extension-ui!
  (check (chan-recv! reply 1000 'missing) => #f)
  (check (pi-app-active-selector app) => #f)
  ;; 已有活跃 selector 时进入队列，drain 安装时同样捕获非法值并回传 #f
  (handle-extension-ui! app 'select "先打开" '("x") (make-chan 1))
  (check-true (component? (pi-app-active-selector app)))
  (handle-extension-ui! app 'select "坏项" '("y") reply '((escape-hint . #t)))
  (pi-app-handle-input! app 'escape)
  (check (chan-recv! reply 1000 'missing) => #f)
  (check (pi-app-active-selector app) => #f)
) ;let*

(check-report)
