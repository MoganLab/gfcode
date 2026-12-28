;; json->pi-compaction-settings
;; 将 JSON 对象（settings.json 中的 compaction 字段）转换为 <pi-compaction-settings> record。
;;
;; 语法
;; ----
;; (json->pi-compaction-settings obj)
;;
;; 参数
;; ----
;; obj : json-object? | null?
;; string->json 解析出的 JSON 对象或空列表。
;;
;; 返回值
;; ----
;; pi-compaction-settings?
;; 解析后的压缩配置 record；缺失字段使用默认值。仅当 JSON 中显式给出合法的整数 reserveTokens 时，
;; 才按显式 reserveTokens 阈值判定；否则使用动态默认阈值（窗口 >= 260 × 1024 时 50%）。

(import (liii check) (liii json) (liii pi code core compaction tokens))

(check-set-mode! 'report-failed)

(check-true (procedure? json->pi-compaction-settings))

;; 1. 完整 JSON 解析（含 JSON 布尔 true/false）
(let* ((j (string->json "{\"enabled\":false,\"reserveTokens\":8000,\"keepRecentTokens\":9000}"
          ) ;string->json
       ) ;j
       (s (json->pi-compaction-settings j))
      ) ;
  (check-true (pi-compaction-settings? s))
  (check (pi-compaction-settings-enabled s) => #f)
  (check (pi-compaction-settings-reserve-tokens s) => 8000)
  (check (pi-compaction-settings-keep-recent-tokens s) => 9000)
) ;let*

;; 2. 空对象与空列表输入：使用默认值
(let ((s1 (json->pi-compaction-settings (string->json "{}")))
      (s2 (json->pi-compaction-settings '()))
     ) ;
  (check-true (pi-compaction-settings? s1))
  (check (pi-compaction-settings-enabled s1) => #t)
  (check (pi-compaction-settings-reserve-tokens s1) => 16384)
  (check (pi-compaction-settings-keep-recent-tokens s1) => 20000)
  (check-true (pi-compaction-settings? s2))
  (check (pi-compaction-settings-enabled s2) => #t)
) ;let

;; 3. 非法字段回退默认值，非对象输入抛出 type-error；非法 reserveTokens 不算显式配置
(let ((s (json->pi-compaction-settings (string->json "{\"enabled\":\"bad\",\"reserveTokens\":\"x\",\"keepRecentTokens\":null}"
                                       ) ;string->json
         ) ;json->pi-compaction-settings
      ) ;s
     ) ;
  (check-true (pi-compaction-settings? s))
  (check (pi-compaction-settings-enabled s) => #t)
  (check (pi-compaction-settings-reserve-tokens s) => 16384)
  (check (pi-compaction-settings-keep-recent-tokens s) => 20000)
  (check-true (pi-should-compact? 136000 272000 s))
) ;let

;; 4. 仅配置 enabled 或 keepRecentTokens 不抑制 50% 默认水位；显式 reserveTokens 始终优先
(let ((s (json->pi-compaction-settings (string->json "{\"enabled\":true,\"keepRecentTokens\":9000}")
         ) ;json->pi-compaction-settings
      ) ;s
     ) ;
  (check-true (pi-should-compact? 136000 272000 s))
) ;let
(let ((s (json->pi-compaction-settings (string->json "{\"reserveTokens\":16384}"))))
  (check (pi-compaction-settings-reserve-tokens s) => 16384)
  (check-false (pi-should-compact? 136000 272000 s))
  (check-true (pi-should-compact? 255617 272000 s))
) ;let
(let ((s (json->pi-compaction-settings (string->json "{\"reserveTokens\":600000}"))))
  (check (pi-compaction-settings-reserve-tokens s) => 600000)
  (check-true (pi-should-compact? 400001 1000000 s))
) ;let
(let ((s (json->pi-compaction-settings '((reserveTokens . 16384)))))
  (check (pi-compaction-settings-reserve-tokens s) => 16384)
  (check-false (pi-should-compact? 136000 272000 s))
) ;let

(check-catch 'type-error (json->pi-compaction-settings #f))
(check-catch 'type-error (json->pi-compaction-settings "bad"))
(check-catch 'type-error (json->pi-compaction-settings 123))
(check-catch 'type-error
  (json->pi-compaction-settings (make-pi-compaction-settings #f 4096 10000))
) ;check-catch

(check-report)
