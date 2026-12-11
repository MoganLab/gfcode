;; pi-app-session-file
;; 获取应用实例记录的当前会话文件路径（退出统计用）。
;;
;; 语法
;; ----
;; (pi-app-session-file app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; string 或 #f
;; 当前会话文件路径；--resume/显式 session-file 启动或 /resume 切换后有值，
;; 新建/--continue 启动时为 #f。

(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

;; 未传 :session-file 构建时默认为 #f
(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check (pi-app-session-file app) => #f)
) ;let

;; 显式 :session-file 构建时被记录
(let ((app (make-pi-app
             :terminal     (make-virtual-terminal :width 80 :height 24)
             :session-file "/tmp/some-session.jsonl"
           ) ;make-pi-app
      ) ;app
     ) ;
  (check (pi-app-session-file app) => "/tmp/some-session.jsonl")
) ;let

(check-report)
