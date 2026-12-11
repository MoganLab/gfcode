;; %pi-app-prompt-history-seeded?-set!
;; 设置磁盘 prompt 历史是否已灌入的标志。
;;
;; 语法
;; ----
;; (%pi-app-prompt-history-seeded?-set! app val)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; val : boolean
;; 新的灌入标志。
;;
;; 返回值
;; ----
;; unspecified
;; 返回值未指定。

(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check (pi-app-prompt-history-seeded? app) => #f)
  (%pi-app-prompt-history-seeded?-set! app #t)
  (check (pi-app-prompt-history-seeded? app) => #t)
  (%pi-app-prompt-history-seeded?-set! app #f)
  (check (pi-app-prompt-history-seeded? app) => #f)
) ;let

(check-report)
