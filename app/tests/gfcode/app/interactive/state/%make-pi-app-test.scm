;; %make-pi-app
;; 构造 <pi-app> 状态记录底层的底层构造函数。
;;
;; 语法
;; ----
;; (%make-pi-app ...)
;;
;; 参数
;; ----
;; 详见底层 record 字段定义。
;;
;; 返回值
;; ----
;; pi-app?
;; 应用状态实例。

(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check-true (pi-app? app))
  ;; 跨会话 prompt 历史字段：未传 :session-dir 时不读盘、尚未灌入
  (check (pi-app-session-dir app) => #f)
  (check (pi-app-prompt-history-seeded? app) => #f)
) ;let

;; 构造时传入 :session-dir：字段就位，seeded 仍为假（首次按 Up 才懒加载）
(let ((app (make-pi-app
             :terminal    (make-virtual-terminal :width 80 :height 24)
             :session-dir "/tmp/pi-1420-session"
           ) ;make-pi-app
      ) ;app
     ) ;
  (check-true (pi-app? app))
  (check (pi-app-session-dir app) => "/tmp/pi-1420-session")
  (check (pi-app-prompt-history-seeded? app) => #f)
  (%pi-app-prompt-history-seeded?-set! app #t)
  (check (pi-app-prompt-history-seeded? app) => #t)
) ;let

(check-report)
