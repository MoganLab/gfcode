;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 会话 JSONL 的追加写入层：条目追加、末条 id 查询与状态条目写入。
;; 独立成库既保证 session-manager 主文件不超出行数上限，也让状态条目
;; 复用与消息条目一致的 id / parentId / timestamp 生成与退避重试语义。
(define-library (liii pi code core session-manager append)
  (import (scheme base)
    (scheme file)
    (liii string)
    (liii path)
    (liii json)
    (liii uuid)
    (liii time)
    (liii pi ai time)
    (liii pi code core session-entry)
  ) ;import
  (export append-session-entry! append-session-entry-at-leaf!
    find-last-session-message-id append-session-state-entry!
  ) ;export
  (begin
    (define (%extract-id-from-line line)
      (let ((trimmed (string-trim line)))
        (if (<= (string-length trimmed) 0)
          #f
          (let ((parsed (catch #t (lambda () (string->json trimmed)) (lambda _ #f))))
            (and parsed (assoc "id" parsed) (cdr (assoc "id" parsed)))
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (find-last-session-message-id file-path)
      (let ((p-str (if (string? file-path) file-path (path->string file-path))))
        (if (not (file-exists? p-str))
          #f
          (let ((lines (path-read-lines p-str)) (last-id #f))
            (for-each
              (lambda (line)
                (let ((mid (%extract-id-from-line line)))
                  (when mid
                    (set! last-id mid)
                  ) ;when
                ) ;let
              ) ;lambda
              lines
            ) ;for-each
            last-id
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (%append-entry-safe! p-str entry-json-str)
      (let loop
        ((attempt 0))
        (or
          (catch #t
            (lambda ()
              (let ((port (open-output-file p-str "a")))
                (display entry-json-str port)
                (newline port)
                (close-output-port port)
                #t
              ) ;let
            ) ;lambda
            (lambda args #f)
          ) ;catch
          (if (< attempt 5)
            (begin
              (sleep 0.05)
              (loop (+ attempt 1))
            ) ;begin
            (error 'io-error (string-append "cannot append session entry: " p-str))
          ) ;if
        ) ;or
      ) ;let
    ) ;define

    (define (append-session-entry! file-path entry-json-str)
      (let ((p-str (if (string? file-path) file-path (path->string file-path))))
        (%append-entry-safe! p-str entry-json-str)
      ) ;let
    ) ;define

    (define (%leaf-entry-line? line leaf)
      (let ((obj (catch #t (lambda () (string->json line)) (lambda _ #f))))
        (and (json-object? obj)
          (equal? (json-ref-string obj "id" "") leaf)
          (not (equal? (json-ref-string obj "type" "") "session"))
        ) ;and
      ) ;let
    ) ;define

    (define (%leaf-in-session? lines leaf)
      (and (pair? lines)
        (or (%leaf-entry-line? (car lines) leaf) (%leaf-in-session? (cdr lines) leaf))
      ) ;and
    ) ;define

    (define (%file-terminated? p-str)
      (let ((lines (path-read-lines p-str #t)))
        (let loop
          ((rest lines))
          (cond ((null? rest) #t)
                ((null? (cdr rest))
                 (let ((last (car rest)))
                   (and (string? last)
                     (> (string-length last) 0)
                     (char=? (string-ref last (- (string-length last) 1)) #\newline)
                   ) ;and
                 ) ;let
                ) ;
                (else (loop (cdr rest)))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    (define (%line-terminated? p-str row)
      (let ((lines (path-read-lines p-str #t row 1)))
        (cond ((null? lines) 'unknown)
              ((not (null? (path-read-lines p-str #f (+ row 1) 1))) 'unknown)
              (else
                (let ((line (car lines)))
                  (if
                    (and (string? line)
                      (> (string-length line) 0)
                      (char=? (string-ref line (- (string-length line) 1)) #\newline)
                    ) ;and
                    'terminated
                    'unterminated
                  ) ;if
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define* (append-session-entry-at-leaf! file
               leaf
               make-entry
               (verified-leaf? #f)
               (row-receiver #f)
               (verified-row #f)
             ) ;append-session-entry-at-leaf!
      (and file
        (let* ((p-str (if (string? file) file (path->string file))) (id (uuid4)))
          ;; verified-leaf? 必须为布尔：传入 0 或 "false" 等非布尔真值会
          ;; 静默跳过校验，故显式报 type-error。
          (unless (boolean? verified-leaf?)
            (error 'type-error "verified-leaf? must be a boolean" verified-leaf?)
          ) ;unless
          ;; leaf 必须为 #f 或非空字符串：无论是否校验父条目存在性都不允许
          ;; 42 或 "" 等非法 parentId 落盘，只跳过昂贵的文件存在性查找。
          (unless
            (or (not leaf) (and (string? leaf) (not (string-null? leaf))))
            (error 'value-error "invalid session leaf" leaf)
          ) ;unless
          ;; 会话文件必须非空（首行为会话头）：verified 路径此前跳过非空检查，
          ;; 在空文件上追加会使首条记录不是会话头，read-session-id 无法读取。
          ;; 无论是否校验父条目都拒绝空文件。
          (unless (and (file-exists? p-str) (pair? (path-read-lines p-str #f 0 1)))
            (error 'value-error "session file is empty or missing" p-str)
          ) ;unless
          (unless verified-leaf?
            (let ((lines (path-read-lines p-str #t)))
              (when (and (procedure? row-receiver) (pair? lines))
                (row-receiver (length lines))
              ) ;when
              (unless
                (and (pair? lines)
                  (or (not leaf)
                    (and (string? leaf) (not (string-null? leaf)) (%leaf-in-session? lines leaf))
                  ) ;or
                ) ;and
                (error 'value-error "invalid session leaf" leaf)
              ) ;unless
            ) ;let
          ) ;unless
          ;; 先构造、校验并序列化条目，再修改文件：避免构造函数抛异常或
          ;; 返回错误链接时已改动文件（此前补换行发生在 make-entry 之前）。
          (let* ((entry (make-entry id leaf (pi-iso-8601-utc-now)))
                 (obj (pi-session-entry->json entry))
                 (entry-json (json->string obj))
                ) ;
            (unless (and (equal? (json-ref obj "id") id)
                      (equal? (json-ref obj "parentId") (or leaf 'null))
                    ) ;and
              (error 'value-error "constructor changed entry linkage")
            ) ;unless
            ;; 若需要补换行，将其与条目在同一受保护的 append 中一次性写入，
            ;; 复用 append-session-entry! 的退避重试，避免额外端口与异常风险。
            (let ((needs-newline?
                    (case (if (and verified-leaf? (integer? verified-row) (>= verified-row 0))
                            (%line-terminated? p-str verified-row)
                            'unknown
                          ) ;if
                          ((unterminated) #t)
                          ((terminated) #f)
                          (else (not (%file-terminated? p-str)))
                    ) ;case
                  ) ;needs-newline?
                 ) ;
              (append-session-entry! p-str
                (if needs-newline? (string-append "\n" entry-json) entry-json)
              ) ;append-session-entry!
            ) ;let
            id
          ) ;let*
        ) ;let*
      ) ;and
    ) ;define*

    (define (%append-state-entry-once! sfile type fields)
      (let* ((sid (uuid4))
             (parent-id (find-last-session-message-id sfile))
             (now-iso (pi-iso-8601-utc-now))
             (entry (pi-session-state-entry type sid parent-id now-iso fields))
            ) ;
        (append-session-entry! sfile (json->string (pi-session-entry->json entry)))
        sid
      ) ;let*
    ) ;define

    (define (append-session-state-entry! sfile type fields)
      (if (not sfile)
        #f
        (let loop
          ((attempt 0))
          (or (catch #t
                (lambda () (%append-state-entry-once! sfile type fields))
                (lambda args #f)
              ) ;catch
            (if (< attempt 5)
              (begin
                (sleep 0.05)
                (loop (+ attempt 1))
              ) ;begin
              (error 'io-error
                (string-append "cannot append session state entry: "
                  (if (string? sfile) sfile (path->string sfile))
                ) ;string-append
              ) ;error
            ) ;if
          ) ;or
        ) ;let
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
