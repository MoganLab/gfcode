;; pi-app-session-dir
;; 读取跨会话 prompt 历史的来源目录。
;;
;; 语法
;; ----
;; (pi-app-session-dir app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; (or string #f)
;; 会话目录路径；未启用（--no-session / --no-prompt-history）时为 #f。

(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(let ((app (make-pi-app
             :terminal    (make-virtual-terminal :width 80 :height 24)
             :session-dir "/tmp/pi-session-dir"
           ) ;make-pi-app
      ) ;app
     ) ;
  (check (pi-app-session-dir app) => "/tmp/pi-session-dir")
) ;let

(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check (pi-app-session-dir app) => #f)
) ;let

(check-report)
