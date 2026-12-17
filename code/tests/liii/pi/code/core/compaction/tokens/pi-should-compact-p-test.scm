;; pi-should-compact?
;; 判断当前上下文 token 数是否达到压缩阈值。
;;
;; 语法
;; ----
;; (pi-should-compact? context-tokens context-window settings)
;;
;; 参数
;; ----
;; context-tokens : number
;; 当前上下文已占用的 token 数。
;;
;; context-window : number
;; 模型上下文窗口大小。
;;
;; settings : pi-compaction-settings
;; 压缩配置记录。
;;
;; 返回值
;; ----
;; boolean
;; 达到压缩阈值时返回 #t，否则返回 #f。

(import (liii check) (liii pi code core compaction))

(check-set-mode! 'report-failed)

;; contextWindow - reserveTokens 为阈值
(let ((s (make-pi-compaction-settings #t 20 20000)))
  (check (pi-should-compact? 81 100 s) => #t)
  (check (pi-should-compact? 80 100 s) => #f)
) ;let

;; enabled=false 不触发
(let ((s (make-pi-compaction-settings #f 20 20000)))
  (check (pi-should-compact? 1000 100 s) => #f)
) ;let

;; 默认设置使用默认阈值
(let ((s (pi-compaction-default-settings)))
  (check (pi-should-compact? 16383 100000 s) => #f)
  (check (pi-should-compact? 90000 100000 s) => #t)
) ;let

;; 与 pi agent 一致，reserveTokens 不按上下文窗口比例封顶。
(let ((s (make-pi-compaction-settings #t 120000 20000)))
  ;; 128000 - 120000 = 8000，只有严格超过阈值才触发。
  (check-false (pi-should-compact? 8000 128000 s))
  (check-true (pi-should-compact? 8001 128000 s))
) ;let

;; 小窗口应按配置中的 reserveTokens 原值判定。
(check-false (pi-should-compact? 4096 8192 (make-pi-compaction-settings #t 4096 2000))
) ;check-false
(check-true (pi-should-compact? 4097 8192 (make-pi-compaction-settings #t 4096 2000))
) ;check-true

(check-report)
