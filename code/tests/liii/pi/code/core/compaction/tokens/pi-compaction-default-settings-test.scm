;; pi-compaction-default-settings
;; 获取默认的压缩配置（不视为显式指定 reserveTokens）。
;;
;; 语法
;; ----
;; (pi-compaction-default-settings)
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ----
;; pi-compaction-settings
;; 默认压缩配置记录：enabled=#t，reserveTokens=16384（仅作小窗口默认与访问器回退值），
;; keepRecentTokens=20000；窗口 >= 260 × 1024 时按 50% 水位判定。

(import (liii check) (liii pi code core compaction))

(check-set-mode! 'report-failed)

;; 与 pi SETTINGS_DEFAULTS.compaction 一致
(let ((s (pi-compaction-default-settings)))
  (check (pi-compaction-settings-enabled s) => #t)
  (check (pi-compaction-settings-reserve-tokens s) => 16384)
  (check (pi-compaction-settings-keep-recent-tokens s) => 20000)
  (check-true (pi-should-compact? 136000 272000 s))
) ;let

(check-report)
