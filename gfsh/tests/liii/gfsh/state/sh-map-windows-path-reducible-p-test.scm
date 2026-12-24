;; sh-map-windows-path-reducible?
;; 判断路径是否可被 sh-map-windows-path 规范化（/tmp 或单字母盘符），
;; 供 MSYS 预检决定是否放行。
;;
;; 语法
;; ----
;; (sh-map-windows-path-reducible? s) -> boolean?
;;
;; 参数
;; ----
;; s : any?
;; 待判定的值。
;;
;; 返回值
;; -----
;; boolean?
;; s 为 /tmp、/tmp/... 或 /<字母>、/<字母>/... 时返回 #t；其余返回 #f。

(import (scheme base)
  (liii check)
  (liii gfsh state)
) ;import
(check-set-mode! 'report-failed)

(check-true (sh-map-windows-path-reducible? "/tmp"))
(check-true (sh-map-windows-path-reducible? "/tmp/a.txt"))
(check-true (sh-map-windows-path-reducible? "/c"))
(check-true (sh-map-windows-path-reducible? "/c/"))
(check-true (sh-map-windows-path-reducible? "/c/Users/x"))
(check-true (sh-map-windows-path-reducible? "/D/project"))
(check-true (sh-map-windows-path-reducible? "/z/foo"))

(check-false (sh-map-windows-path-reducible? "/tmpfoo"))
(check-false (sh-map-windows-path-reducible? "/abc/foo"))
(check-false (sh-map-windows-path-reducible? "/1/foo"))
(check-false (sh-map-windows-path-reducible? "/usr/bin"))
(check-false (sh-map-windows-path-reducible? "C:/x"))
(check-false (sh-map-windows-path-reducible? "relative/a"))
(check-false (sh-map-windows-path-reducible? ""))
(check-false (sh-map-windows-path-reducible? 123))

(check-report)
