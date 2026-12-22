;; extension-ui-state-widget-values
;; 按位置返回 Widget 行列表列表，供渲染层组合 dock 区域。
;;
;; 语法
;; ----
;; (extension-ui-state-widget-values state placement)
;;
;; 参数
;; ----
;; state : extension-ui-state?
;; placement : symbol，above / below / legacy
;;
;; 返回值
;; ----
;; list 指定位置的 Widget 行列表列表，按插入顺序排列；其它位置的 Widget 不出现。

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

;; 各位置分别返回
(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (extension-ui-state-set! state 'widget "legacy" '("l"))
  (extension-ui-state-set! state
    'widget
    "top"
    '("t")
    '((placement . aboveEditor))
  ) ;extension-ui-state-set!
  (extension-ui-state-set! state
    'widget
    "bot"
    '("b")
    '((placement . belowEditor))
  ) ;extension-ui-state-set!
  (check (extension-ui-state-widget-values state 'legacy) => '(("l")))
  (check (extension-ui-state-widget-values state 'above) => '(("t")))
  (check (extension-ui-state-widget-values state 'below) => '(("b")))
) ;let*

;; 同名 Widget 跨位置更新：旧位置不再返回
(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (extension-ui-state-set! state
    'widget
    "todo"
    '("a")
    '((placement . aboveEditor))
  ) ;extension-ui-state-set!
  (extension-ui-state-set! state
    'widget
    "todo"
    '("b")
    '((placement . belowEditor))
  ) ;extension-ui-state-set!
  (check (extension-ui-state-widget-values state 'above) => '())
  (check (extension-ui-state-widget-values state 'below) => '(("b")))
) ;let*

;; 传 #f 携带任意 placement 都彻底删除
(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (extension-ui-state-set! state
    'widget
    "todo"
    '("x")
    '((placement . aboveEditor))
  ) ;extension-ui-state-set!
  (extension-ui-state-set! state 'widget "todo" #f '((placement . belowEditor)))
  (check (extension-ui-state-widget-values state 'above) => '())
  (check (extension-ui-state-widget-values state 'below) => '())
) ;let*

;; 多个 above Widget 按插入顺序返回；同名更新移到末尾
(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (extension-ui-state-set! state 'widget "a" '("A") '((placement . aboveEditor)))
  (extension-ui-state-set! state 'widget "b" '("B") '((placement . aboveEditor)))
  (extension-ui-state-set! state 'widget "a" '("A2") '((placement . aboveEditor)))
  (check (extension-ui-state-widget-values state 'above) => '(("B") ("A2")))
) ;let*

(check-report)
