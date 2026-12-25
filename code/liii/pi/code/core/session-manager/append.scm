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

    (define* (append-session-entry-at-leaf! file
               leaf
               make-entry
               (verified-leaf? #f)
               (row-receiver #f)
             ) ;append-session-entry-at-leaf!
      (and file
        (let ((id (uuid4)))
          (unless verified-leaf?
            (let ((lines (path-read-lines file #t)))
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
              ;; 保证追加从有效 JSONL 记录边界开始：若已有内容不以换行结尾，
              ;; 先补一个换行，避免新条目与上一行拼成不可读的单行。
              (let* ((last (and (pair? lines) (car (reverse lines))))
                     (last-idx (and (string? last) (> (string-length last) 0) (- (string-length last) 1))
                     ) ;last-idx
                    ) ;
                (when
                  (and last-idx (not (char=? (string-ref last last-idx) #\newline)))
                  (let ((port (open-output-file file "a")))
                    (display #\newline port)
                    (close-output-port port)
                  ) ;let
                ) ;when
              ) ;let*
            ) ;let
          ) ;unless
          (let* ((entry (make-entry id leaf (pi-iso-8601-utc-now)))
                 (obj (pi-session-entry->json entry))
                ) ;
            (unless (and (equal? (json-ref obj "id") id)
                      (equal? (json-ref obj "parentId") (or leaf 'null))
                    ) ;and
              (error 'value-error "constructor changed entry linkage")
            ) ;unless
            (append-session-entry! file (json->string obj))
            id
          ) ;let*
        ) ;let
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
