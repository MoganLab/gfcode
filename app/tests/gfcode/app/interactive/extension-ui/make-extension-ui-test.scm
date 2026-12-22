;; make-extension-ui
;; 在 worker 中构造通过通道调用前台的 UI 适配器。
;;
;; 语法
;; ----
;; (make-extension-ui events answers)
;;
;; 参数
;; ----
;; events：通往前台的事件通道；answers：选择和编辑结果的回传通道。
;;
;; 返回值
;; ----
;; 过程关联表；状态更新不等待结果，编辑与选择等待回答。事件发送超时返回 #f。
;; widget 适配器接收 (title value [options])，旧调用发送 (extension_ui widget title value)，
;; 新调用追加 options 发送 (extension_ui widget title value options)。
(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)
(let* ((events (make-chan 2))
       (answers (make-chan 1))
       (ui (make-extension-ui events answers))
      ) ;
  (check ((cdr (assq 'status ui)) "progress" #f) => #t)
  (check (chan-recv! events) => '(extension_ui status "progress" #f))
  (chan-send! answers "" 100)
  (check ((cdr (assq 'editor ui)) "title" "initial") => "")
  (check (chan-recv! events) => '(extension_ui editor "title" "initial"))
) ;let*

(check-report)
