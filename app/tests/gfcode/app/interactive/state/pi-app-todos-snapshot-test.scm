;; %pi-app-todos-snapshot 与 %pi-app-todos-snapshot-set!
;; 读写应用实例上的 Todo 结构化详情快照。
;;
;; 语法
;; ----
;; (%pi-app-todos-snapshot app)
;; (%pi-app-todos-snapshot-set! app value)
;;
;; 参数
;; ----
;; app : pi-app?
;; value : list? or #f
;;
;; 返回值
;; ----
;; 读取器返回当前快照或 #f（初始值）；写入器原地更新快照。

(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import
(check-set-mode! 'report-failed)
(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
      (snap '(((id . 1) (title . "A") (status . pending))))
     ) ;
  (check (%pi-app-todos-snapshot app) => #f)
  (%pi-app-todos-snapshot-set! app snap)
  (check (%pi-app-todos-snapshot app) => snap)
  (%pi-app-todos-snapshot-set! app #f)
  (check (%pi-app-todos-snapshot app) => #f)
) ;let

(check-report)
