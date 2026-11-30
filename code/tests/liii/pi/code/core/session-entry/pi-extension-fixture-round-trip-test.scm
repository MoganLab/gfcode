;; pi-extension-fixture-round-trip
;; 检查 Pi v1.7.0 SessionManager 生成的 v3 JSONL，按字段比较（JSON 键无序）。
;;
;; 语法
;; ----
;; (pi-session-entry->json (json->pi-session-entry obj))
;;
;; 参数
;; ----
;; obj : 从 fixture 读出的会话行。
;;
;; 返回值
;; ----
;; 与原行等价的 JSON 对象。

(import (scheme base)
  (liii check)
  (liii json)
  (liii pi code core session-entry)
  (liii pi code core compaction session)
) ;import
(check-set-mode! 'report-failed)

(define fixture "tests/fixtures/pi-1.7.0-extension.jsonl")

(define entries (pi-read-session-entries fixture))
(check (map (lambda (e) (json-ref e "type")) entries)
  =>
  '("session" "message" "custom" "custom_message")
) ;check

(define (check-fields obj)
  (let ((result (pi-session-entry->json (json->pi-session-entry obj))))
    (check (length result) => (length obj))
    (for-each
      (lambda (field) (check (assoc (car field) result) => field))
      obj
    ) ;for-each
  ) ;let
) ;define
(for-each check-fields entries)
(check-fields (cons '("parentSession" . "parent.jsonl") (car entries)))
(check-fields (cons '("future" . #("value")) (caddr entries)))
(check-fields '(("type" . "future")
                ("id" . "f")
                ("parentId" . null)
                ("metadata" ("x" . false)))
) ;check-fields

(check-report)
