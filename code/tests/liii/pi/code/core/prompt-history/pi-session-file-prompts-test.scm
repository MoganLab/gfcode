;; pi-session-file-prompts
;; 读取单个会话文件里的 user 提问，按新到旧返回。
;;
;; 语法
;; ----
;; (pi-session-file-prompts file-path . opt-limit)
;;
;; 参数
;; ----
;; file-path : (or string path)
;; 会话 JSONL 文件路径。
;;
;; opt-limit : integer（可选）
;; 最多返回的提问条数，缺省不设上限。
;;
;; 返回值
;; ----
;; list
;; user 提问文本列表，按新到旧排列（文件内按出现位置逆序）。
;; 只取 type 为 message 且 message.role 为 user 的条目，content 为字符串或
;; 块数组时统一取文本；空文本、非 user 角色、坏行（非法 JSON）一律跳过且
;; 不抛异常；文件不存在或读失败返回空列表。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii path)
  (liii string)
  (liii tempfile)
  (liii pi code core prompt-history)
) ;import

(check-set-mode! 'report-failed)

(define (write-lines path lines)
  (path-write-text path (string-append (string-join lines "\n") "\n"))
) ;define

(define HEADER
  "{\"type\":\"session\",\"version\":3,\"id\":\"s1\",\"timestamp\":\"2026-12-05T10:00:00.000Z\",\"cwd\":\"/tmp\"}"
) ;define

(define (user-line id text)
  (string-append "{\"type\":\"message\",\"id\":\"" id
    "\",\"parentId\":null,\"timestamp\":\"2026-12-05T10:00:01.000Z\""
    ",\"message\":{\"role\":\"user\",\"content\":\"" text "\"}}"
  ) ;string-append
) ;define

(with-temp-dir
  (lambda (root)
    (define (local name)
      (path->string (path-join root name))
    ) ;define
    ;; 1. 字符串 content 与块数组 content 都能取到，多条 user 消息新在前
    (let ((file (local "mixed.jsonl")))
      (write-lines file
        (list HEADER
          (user-line "m1" "第一条提问")
          "{\"type\":\"message\",\"id\":\"m2\",\"parentId\":\"m1\",\"message\":{\"role\":\"assistant\",\"content\":[{\"type\":\"text\",\"text\":\"回答\"}]}}"
          "{\"type\":\"message\",\"id\":\"m3\",\"parentId\":\"m2\",\"message\":{\"role\":\"user\",\"content\":[{\"type\":\"text\",\"text\":\"第二条追问\"}]}}"
        ) ;list
      ) ;write-lines
      (check (pi-session-file-prompts file) => '("第二条追问"
                                                 "第一条提问"))
    ) ;let

    ;; 2. 坏行、空 user 文本、非 user 角色一律跳过，不抛异常
    (let ((file (local "edge.jsonl")))
      (write-lines file
        (list HEADER
          "{这不是合法 JSON"
          (user-line "b1" "")
          "{\"type\":\"message\",\"id\":\"b2\",\"parentId\":\"b1\",\"message\":{\"role\":\"toolResult\",\"content\":\"工具结果\"}}"
          (user-line "b3" "唯一有效提问")
        ) ;list
      ) ;write-lines
      (check (pi-session-file-prompts file) => '("唯一有效提问"))
    ) ;let

    ;; 3. 块数组里的非文本块不贡献文本；只有坏行的文件返回空列表
    (let ((file (local "blocks.jsonl")))
      (write-lines file
        (list HEADER
          "{\"type\":\"message\",\"id\":\"c1\",\"message\":{\"role\":\"user\",\"content\":[{\"type\":\"image\",\"url\":\"x\"},{\"type\":\"text\",\"text\":\"块文本\"}]}}"
          "{\"type\":\"message\",\"id\":\"c2\",\"message\":{\"role\":\"user\",\"content\":\"\"}}"
        ) ;list
      ) ;write-lines
      (check (pi-session-file-prompts file) => '("块文本"))
    ) ;let

    ;; 4. 文件不存在返回空列表
    (check (pi-session-file-prompts (local "not-exist.jsonl")) => '())

    ;; 5. limit 早停：只解析最新的若干条，更旧的提问不出现
    (let ((file (local "mixed.jsonl")))
      (check (pi-session-file-prompts file 1) => '("第二条追问"))
      (check (pi-session-file-prompts file 0)
        =>
        '("第二条追问" "第一条提问")
      ) ;check
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
