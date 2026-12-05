;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;

;; 磁盘 prompt 历史读取：把会话 JSONL 里的 user 提问按新到旧提取出来，
;; 供交互层在首次按 Arrow Up 时灌进编辑器历史。
;;
;; 纯函数：不依赖 TUI、不写盘、不改会话文件格式；任何单行解析失败都降级为
;; 跳过，坏文件或坏行不影响整体结果（与 session-list 的行级预筛读法同口径）。
;;
;; 两阶段读法（性能关键）：先流式预筛出候选行（只做 string-contains?，不解析
;; JSON），再按新到旧只解析到够数为止。JSON 解析与 catch 是本函数的主要开销，
;; 逐行解析整个大会话文件会把首次 Up 拖到十几秒；两阶段把它压到约 1 秒。
(define-library (liii pi code core prompt-history)
  (export pi-session-file-prompts pi-dir-prompt-history)
  (import (scheme base)
    (scheme file)
    (liii string)
    (liii list)
    (liii path)
    (liii sort)
    (liii json)
    (liii pi code core compaction serialize)
  ) ;import
  (begin

    ;; 行级预筛：只有带 user 角色的行才值得解析，占绝大多数的
    ;; assistant / toolResult / 元数据行直接跳过（照 %scan-all-messages-port）
    (define (%user-role-line? line)
      (or (string-contains? line "\"role\":\"user\"")
        (string-contains? line "\"role\": \"user\"")
      ) ;or
    ) ;define

    ;; 条目 → user 提问文本；非 message 条目、非 user 角色、缺失内容与空文本
    ;; 一律返回 #f（content 字符串与块数组统一走 pi-content->text）
    (define (%entry-prompt entry)
      (and (pair? entry)
        (equal? (json-ref-string entry "type" "") "message")
        (let ((message (json-ref entry "message")))
          (and (pair? message)
            (equal? (json-ref-string message "role" "") "user")
            (let ((content (if (json-contains-key? message "content") (json-ref message "content") "")
                  ) ;content
                 ) ;
              (let ((text (pi-content->text content)))
                (and (string? text) (not (string-null? text)) text)
              ) ;let
            ) ;let
          ) ;and
        ) ;let
      ) ;and
    ) ;define

    ;; 单行 → 提问文本；解析与投影的异常一律降级为跳过
    (define (%line-prompt line)
      (catch #t
        (lambda ()
          (let ((trimmed (string-trim line)))
            (and (not (string-null? trimmed)) (%entry-prompt (string->json trimmed)))
          ) ;let
        ) ;lambda
        (lambda _ #f)
      ) ;catch
    ) ;define

    ;; 第一阶段：流式预筛候选行，按文件内出现位置逆序累积（尾部最新）。
    ;; 只做子串判定，不解析 JSON，也不逐行 catch。
    (define (%candidate-lines port)
      (let loop
        ((line (read-line port)) (acc '()))
        (if (eof-object? line)
          acc
          (loop (read-line port) (if (%user-role-line? line) (cons line acc) acc))
        ) ;if
      ) ;let
    ) ;define

    ;; 第二阶段：按新到旧解析候选行，够 limit 即停（更旧的行不再解析）；
    ;; limit 为 #f 时不设上限。返回顺序与候选行一致（新到旧）
    (define (%prompts-from-lines lines limit)
      (let loop
        ((rest lines) (acc '()) (count 0))
        (if (or (null? rest) (and limit (>= count limit)))
          (reverse acc)
          (let ((text (%line-prompt (car rest))))
            (loop (cdr rest) (if text (cons text acc) acc) (if text (+ count 1) count))
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    ;; 单个会话文件里的 user 提问，按新到旧返回（最多 limit 条）
    (define (%file-prompts p-str limit)
      (if (not (file-exists? p-str))
        '()
        (catch #t
          (lambda ()
            (%prompts-from-lines (call-with-input-file p-str %candidate-lines) limit)
          ) ;lambda
          (lambda _ '())
        ) ;catch
      ) ;if
    ) ;define

    ;; 正整数 limit 归一化；缺省或非正整数视为不设上限（#f）
    (define (%opt-limit opt)
      (and (pair? opt) (integer? (car opt)) (> (car opt) 0) (car opt))
    ) ;define

    (define (pi-session-file-prompts file-path . opt-limit)
      (let ((p-str (if (string? file-path) file-path (path->string file-path))))
        (%file-prompts p-str (%opt-limit opt-limit))
      ) ;let
    ) ;define

    ;; 目录下的会话文件列表：按文件名降序（ISO 时间前缀，字典序即时间序，
    ;; 与 find-latest-session-file 同口径）；目录不存在或不可读返回空列表
    (define (%session-files dir)
      (catch #t
        (lambda ()
          (list-sort (lambda (a b) (string>? a b))
            (map (lambda (f) (if (string? f) f (path->string f))) (path-glob dir "*.jsonl"))
          ) ;list-sort
        ) ;lambda
        (lambda _ '())
      ) ;catch
    ) ;define

    ;; 目录里多个会话文件的 user 提问，按新到旧合并；累积够 limit 即早停，
    ;; 不再读取更旧的会话文件
    (define (pi-dir-prompt-history session-dir . opt-limit)
      (let* ((dir (if (string? session-dir) session-dir (path->string session-dir)))
             (limit (or (%opt-limit opt-limit) 100))
             (files (if (file-exists? dir) (%session-files dir) '()))
            ) ;
        (let loop
          ((rest files) (acc '()) (count 0))
          (if (or (null? rest) (>= count limit))
            acc
            (let ((prompts (%file-prompts (car rest) (- limit count))))
              (loop (cdr rest) (append acc prompts) (+ count (length prompts)))
            ) ;let
          ) ;if
        ) ;let
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
