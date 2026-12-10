;; pi-format-session-summary
;; 退出时一行式统计摘要：时长 / 轮次 / 人类消息 / token / 缓存 / 模型。
;;
;; 语法
;; ----
;; (pi-format-session-summary stats) -> string
;;
;; 参数
;; ----
;; stats : pi-session-stats
;; 会话统计 record（通常由 pi-get-session-stats 生成）。
;;
;; 返回值
;; ----
;; string
;; 单行文本，字段以两个空格分隔；字段缺失时以 “-” 占位。
;;

(import (scheme base)
  (scheme file)
  (liii check)
  (liii path)
  (liii pi code core session-manager)
  (liii pi code core session-name)
  (liii pi code core session-stats)
) ;import

(check-set-mode! 'report-failed)

(define SESSION-FILE
  (path->string (path-join (path-temp-dir) "pi-session-summary-test.jsonl"))
) ;define

(when (file-exists? SESSION-FILE)
  (delete-file SESSION-FILE)
) ;when

;; 头部 08:00:00 -> 第一条 assistant 08:00:05，时长 5 秒；两个不同模型
(save-session-header! SESSION-FILE "summary-id" "2026-10-23T08:00:00.000Z"
  "/tmp/project"
) ;save-session-header!
(save-session-message! SESSION-FILE "{\"role\":\"user\",\"content\":\"hi\"}"
  "msg-user" #f "2026-10-23T08:00:01.000Z"
) ;save-session-message!
(save-session-message! SESSION-FILE
  "{\"role\":\"assistant\",\"model\":\"glm-5.2-maas\",\"content\":[{\"type\":\"text\",\"text\":\"ok\"}],\"usage\":{\"input\":100,\"output\":10,\"cacheRead\":200,\"cacheWrite\":0,\"totalTokens\":310,\"cost\":{\"total\":0.0}}}"
  "msg-a1" "msg-user" "2026-10-23T08:00:05.000Z"
) ;save-session-message!
(save-session-message! SESSION-FILE
  "{\"role\":\"assistant\",\"model\":\"k3.1-pro\",\"content\":[{\"type\":\"text\",\"text\":\"more\"}],\"usage\":{\"input\":50,\"output\":5,\"cacheRead\":100,\"cacheWrite\":0,\"totalTokens\":155,\"cost\":{\"total\":0.0}}}"
  "msg-a2" "msg-a1" "2026-10-23T08:00:05.000Z"
) ;save-session-message!

;; token total = 310 + 155 = 465 -> "465"；缓存 read = 300；模型去重保留出现序
(let ((text (pi-format-session-summary (pi-get-session-stats SESSION-FILE))))
  (check text
    =>
    "时长: 5s  轮次: 2  消息: 1  token: 465  缓存: 300  模型: glm-5.2-maas, k3.1-pro"
  ) ;check
) ;let

;; 内存会话（无文件、无消息）：所有字段退化为占位
(let ((empty (pi-get-session-stats #f)))
  (check (pi-format-session-summary empty)
    =>
    "时长: -  轮次: 0  消息: 0  token: 0  缓存: 0  模型: -"
  ) ;check
) ;let

(delete-file SESSION-FILE)

(check-report)
