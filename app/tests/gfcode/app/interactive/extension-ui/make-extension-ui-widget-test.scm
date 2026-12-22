;; make-extension-ui widget 适配器透传可选 options
;; widget 适配器接收 (title value [options])，发送 (extension_ui widget title value options)。
;; 旧调用 (title value) 发送 (extension_ui widget title value)，不携带 options。
;;
;; 语法
;; ----
;; ((cdr (assq 'widget ui)) title value [options])
;;
;; 参数
;; ----
;; ui：make-extension-ui 返回的适配器关联表；title 为 Widget 标题；
;; value 为行列表或 #f；options 为可选 alist，含 (placement . aboveEditor)/(placement . belowEditor)。
;;
;; 返回值
;; ----
;; 状态更新不等待结果，返回 #t；事件发送超时返回 #f。

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)

;; 1. 旧调用：事件为 (extension_ui widget title value)
(let* ((events (make-chan 2))
       (answers (make-chan 1))
       (ui (make-extension-ui events answers))
      ) ;
  (check ((cdr (assq 'widget ui)) "progress" '("one")) => #t)
  (check (chan-recv! events) => '(extension_ui widget "progress" ("one")))
) ;let*

;; 2. 新调用：事件追加 options alist
(let* ((events (make-chan 2))
       (answers (make-chan 1))
       (ui (make-extension-ui events answers))
      ) ;
  (check ((cdr (assq 'widget ui)) "top" '("t") '((placement . aboveEditor)))
    =>
    #t
  ) ;check
  (check (chan-recv! events)
    =>
    '(extension_ui widget "top" ("t") ((placement . aboveEditor)))
  ) ;check
) ;let*

(check-report)
