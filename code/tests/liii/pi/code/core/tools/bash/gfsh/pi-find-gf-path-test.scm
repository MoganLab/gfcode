;; pi-find-gf-path
;; 查找可用的 gf/gfsh 可执行文件路径
;;
;; 语法
;; ----
;; (pi-find-gf-path)
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ------
;; string?，非空的路径字符串

(import (liii check) (liii pi code core tools bash gfsh))

(check-set-mode! 'report-failed)

(let ((path (pi-find-gf-path)))
  (check-true (string? path))
  (check-true (> (string-length path) 0))
) ;let

(check-report)
