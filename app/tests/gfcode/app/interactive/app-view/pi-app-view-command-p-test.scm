;; pi-app-view-command?
;; 判定输入文本是否为 /view 命令。
;;
;; 语法
;; ----
;; (pi-app-view-command? text)
;;
;; 参数
;; ----
;; text : string?
;; 已去除首尾空白的用户输入。
;;
;; 返回值
;; ----
;; #t 当 text 为 "/view" 或以 "/view " 开头，否则 #f。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii string)
  (gfcode app interactive app-view)
) ;import
(check-set-mode! 'report-failed)

(check-true (pi-app-view-command? "/view"))
(check-true (pi-app-view-command? "/view README.md"))
(check-true (pi-app-view-command? "/view --ref main"))
(check-true (pi-app-view-command? "/view -h"))
(check-false (pi-app-view-command? "/model"))
(check-false (pi-app-view-command? "/viewing"))
(check-false (pi-app-view-command? "view"))
(check-false (pi-app-view-command? "/review"))

(check-report)
