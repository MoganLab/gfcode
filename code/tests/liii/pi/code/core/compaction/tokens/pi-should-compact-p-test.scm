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
;; 压缩配置记录；未显式配置 reserveTokens 时，窗口 >= 260 × 1024（266240）按 50% 水位判定，
;; 否则按默认 reserveTokens=16384 判定；显式配置 reserveTokens 时始终以配置值为准。
;;
;; 返回值
;; ----
;; boolean
;; 达到压缩阈值时返回 #t，否则返回 #f。

(import (liii check) (liii pi code core compaction))

(check-set-mode! 'report-failed)

;; 显式 reserveTokens 优先：contextWindow - reserveTokens 为阈值
(let ((s (make-pi-compaction-settings #t 20 20000)))
  (check (pi-should-compact? 81 100 s) => #t)
  (check (pi-should-compact? 80 100 s) => #f)
) ;let

;; enabled=false 不触发
(let ((s (make-pi-compaction-settings #f 20 20000)))
  (check (pi-should-compact? 1000 100 s) => #f)
) ;let

;; 显式 reserveTokens 高于 50% 触发点时不提前压缩
(let ((s (make-pi-compaction-settings #t 16384 20000)))
  (check-false (pi-should-compact? 500000 1000000 s))
  (check-false (pi-should-compact? 983616 1000000 s))
  (check-true (pi-should-compact? 983617 1000000 s))
) ;let

;; 显式 reserveTokens 低于 50% 触发点时更早压缩
(let ((s (make-pi-compaction-settings #t 600000 20000)))
  (check-false (pi-should-compact? 400000 1000000 s))
  (check-true (pi-should-compact? 400001 1000000 s))
) ;let

;; 默认设置：小窗口使用默认 reserveTokens=16384
(let ((s (pi-compaction-default-settings)))
  (check (pi-should-compact? 83616 100000 s) => #f)
  (check (pi-should-compact? 83617 100000 s) => #t)
  (check (pi-should-compact? 239616 256000 s) => #f)
  (check (pi-should-compact? 239617 256000 s) => #t)
) ;let

;; 与 pi agent 一致，显式 reserveTokens 不按上下文窗口比例封顶。
(let ((s (make-pi-compaction-settings #t 120000 20000)))
  ;; 128000 - 120000 = 8000，只有严格超过阈值才触发。
  (check-false (pi-should-compact? 8000 128000 s))
  (check-true (pi-should-compact? 8001 128000 s))
) ;let

;; 显式小窗口预留量按原值判定。
(check-false (pi-should-compact? 4096 8192 (make-pi-compaction-settings #t 4096 2000))
) ;check-false
(check-true (pi-should-compact? 4097 8192 (make-pi-compaction-settings #t 4096 2000))
) ;check-true

;; 256 × 1024（262144）仍沿用默认 reserveTokens，保持 256k 模型多利用上下文。
(let ((s (pi-compaction-default-settings)))
  (check-false (pi-should-compact? 245760 262144 s))
  (check-true (pi-should-compact? 245761 262144 s))
) ;let

;; 260 × 1024（266240）分界线：严格小于分界线沿用旧规则，等于或超过则在 50% 触发。
(let ((s (pi-compaction-default-settings)))
  (let ((below (- (* 260 1024) 1)))
    (check-false (pi-should-compact? (- below 16384) below s))
    (check-true (pi-should-compact? (+ (- below 16384) 1) below s))
  ) ;let
  (check-false
    (pi-should-compact? (- (quotient (* 260 1024) 2) 1) (* 260 1024) s)
  ) ;check-false
  (check-true (pi-should-compact? (quotient (* 260 1024) 2) (* 260 1024) s))
) ;let

;; 奇数窗口达到 50% 的整数 token 数即触发：floor(w/2) 不触发，floor(w/2)+1 触发。
(let ((s (pi-compaction-default-settings)) (window 266241))
  (check-false (pi-should-compact? 133120 window s))
  (check-true (pi-should-compact? 133121 window s))
) ;let

;; 272k GPT 默认在 136000 触发，显式 reserveTokens 时按显式值触发。
(check-false (pi-should-compact? 135999 272000 (pi-compaction-default-settings))
) ;check-false
(check-true (pi-should-compact? 136000 272000 (pi-compaction-default-settings)))
(check-false (pi-should-compact? 255616 272000 (make-pi-compaction-settings #t 16384 20000))
) ;check-false
(check-true (pi-should-compact? 255617 272000 (make-pi-compaction-settings #t 16384 20000))
) ;check-true

(check-report)
