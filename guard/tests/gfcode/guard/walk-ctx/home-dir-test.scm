;; home-dir
;; 返回当前用户 home 目录路径，无法确定时返回 #f。
;;
;; 语法
;; ----
;; (home-dir)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; string? 或 #f
;; Windows 取 USERPROFILE，其余取 HOME；空串或缺失返回 #f。

(import (scheme base) (liii check) (liii string) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define h (home-dir))
(check-true
  (or (not h) (and (string? h) (not (string-null? h))))
) ;check-true

(check-report)
