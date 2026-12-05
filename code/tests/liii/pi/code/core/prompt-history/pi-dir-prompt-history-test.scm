;; pi-dir-prompt-history
;; 合并会话目录下多个会话文件的 user 提问，按新到旧返回。
;;
;; 语法
;; ----
;; (pi-dir-prompt-history session-dir . opt-limit)
;;
;; 参数
;; ----
;; session-dir : (or string path)
;; 会话目录路径。
;;
;; opt-limit : integer（可选）
;; 最多返回的提问条数，缺省为 100。
;;
;; 返回值
;; ----
;; list
;; user 提问文本列表：文件按文件名降序（ISO 时间前缀，字典序即时间序），
;; 文件内按出现位置逆序，整体新到旧。累积达到 limit 即早停，不再读取更旧
;; 的会话文件，结果不超过 limit；目录不存在、文件读失败都返回空列表；
;; 结果不含空串。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii path)
  (liii string)
  (liii tempfile)
  (liii pi code core prompt-history)
) ;import

(check-set-mode! 'report-failed)

(define HEADER
  "{\"type\":\"session\",\"version\":3,\"id\":\"s1\",\"timestamp\":\"2026-12-05T10:00:00.000Z\",\"cwd\":\"/tmp\"}"
) ;define

(define (user-line id text)
  (string-append "{\"type\":\"message\",\"id\":\"" id
    "\",\"parentId\":null,\"timestamp\":\"2026-12-05T10:00:01.000Z\""
    ",\"message\":{\"role\":\"user\",\"content\":\"" text "\"}}"
  ) ;string-append
) ;define

(define (write-session file prompts)
  (let loop
    ((rest prompts) (index 0) (acc (list HEADER)))
    (if (null? rest)
      (path-write-text file (string-append (string-join (reverse acc) "\n") "\n"))
      (loop (cdr rest)
        (+ index 1)
        (cons (user-line (string-append "m" (number->string index)) (car rest)) acc)
      ) ;loop
    ) ;if
  ) ;let
) ;define

(with-temp-dir
  (lambda (root)
    (define dir (path->string (path-join root "session")))
    (path-mkdir dir :parents #t :exist-ok #t)
    (define (local name)
      (path->string (path-join dir name))
    ) ;define
    (write-session (local "2026-12-05T10-00-00-000Z_s-old.jsonl")
      '("旧会话甲的提问" "旧会话甲的追问")
    ) ;write-session
    (write-session (local "2026-12-06T09-00-00-000Z_s-new.jsonl")
      '("会话乙的提问" "会话乙的追问")
    ) ;write-session
    ;; 边界文件：坏行、空 user 文本、非 user 角色，不贡献任何条目
    (path-write-text (local "2026-12-04T09-00-00-000Z_s-bad.jsonl")
      (string-append HEADER
        "\n{这不是合法 JSON\n"
        (user-line "b1" "")
        "\n"
        "{\"type\":\"message\",\"id\":\"b2\",\"message\":{\"role\":\"toolResult\",\"content\":\"工具结果\"}}\n"
      ) ;string-append
    ) ;path-write-text
    ;; 非 jsonl 文件不参与合并
    (path-write-text (local "notes.txt") "user 文本但不是会话文件\n")

    ;; 1. 多个文件按文件名降序合并：新会话在前，同一会话内新消息在前
    (check (pi-dir-prompt-history dir)
      =>
      '("会话乙的追问" "会话乙的提问" "旧会话甲的追问"
        "旧会话甲的提问")
    ) ;check

    ;; 2. limit 早停：结果不超过 limit，更旧会话的提问不出现
    (check (pi-dir-prompt-history dir 1) => '("会话乙的追问"))
    (check (pi-dir-prompt-history dir 3)
      =>
      '("会话乙的追问" "会话乙的提问" "旧会话甲的追问")
    ) ;check

    ;; 3. 目录不存在返回空列表；空目录同样返回空列表
    (check (pi-dir-prompt-history (path->string (path-join root "not-exist")))
      =>
      '()
    ) ;check
    (let ((empty-dir (path->string (path-join root "empty"))))
      (path-mkdir empty-dir :parents #t :exist-ok #t)
      (check (pi-dir-prompt-history empty-dir) => '())
    ) ;let

    ;; 4. 结果不含空串
    (check-true (not (member "" (pi-dir-prompt-history dir))))
  ) ;lambda
) ;with-temp-dir

(check-report)
