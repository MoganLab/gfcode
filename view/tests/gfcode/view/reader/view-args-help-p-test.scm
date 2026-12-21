;; view-args-help?
;; 读取参数向量的 help? 字段（-h/--help 标记）。
;;
;; 语法
;; ----
;; (view-args-help? a)
;;
;; 参数
;; ----
;; a : view-args? 结果向量
;;
;; 返回值
;; ----
;; #t 当参数为 -h 或 --help，否则 #f。

(import (scheme base) (liii check) (gfcode view reader))
(check-set-mode! 'report-failed)

(check-true (view-args-help? (parse-view-args '("-h"))))
(check-true (view-args-help? (parse-view-args '("--help"))))
(check-false (view-args-help? (parse-view-args '("file"))))
(check-false (view-args-help? (parse-view-args '("--ref" "main"))))

(check-report)
