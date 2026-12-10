;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; /session 核心统计：从持久化 entries 聚合消息、token 与费用，并格式化为纯文本
(define-library (liii pi code core session-stats)
  (import (scheme base)
    (scheme file)
    (liii string)
    (liii list)
    (liii date-time)
    (liii pi code core compaction session)
    (liii pi code core session-stats token-stats)
    (liii pi code core session-stats stats)
  ) ;import
  (export pi-get-session-stats pi-format-session-stats pi-format-session-summary
    make-pi-session-token-stats pi-session-token-stats?
    pi-session-token-stats-input pi-session-token-stats-output
    pi-session-token-stats-cache-read pi-session-token-stats-cache-write
    pi-session-token-stats-total make-pi-session-stats pi-session-stats?
    pi-session-stats-session-file pi-session-stats-session-id
    pi-session-stats-session-name pi-session-stats-total-messages
    pi-session-stats-user-messages pi-session-stats-assistant-messages
    pi-session-stats-tool-calls pi-session-stats-tool-results
    pi-session-stats-tokens pi-session-stats-cost pi-format-token-count
    pi-calculate-cache-hit-rate pi-format-token-stats
    pi-session-token-stats-add-usage! pi-session-stats-models
    pi-session-stats-duration-seconds
  ) ;export
  (begin

    (define (%ref obj key default)
      (if (not (pair? obj))
        default
        (let* ((str-key (if (symbol? key) (symbol->string key) key))
               (sym-key (if (string? key) (string->symbol key) key))
               (pair (or (assoc key obj) (assoc str-key obj) (assoc sym-key obj)))
              ) ;
          (if (pair? pair) (cdr pair) default)
        ) ;let*
      ) ;if
    ) ;define

    (define (%content-list content)
      (cond ((vector? content) (vector->list content))
            ((list? content) content)
            (else '())
      ) ;cond
    ) ;define

    (define (%iso->seconds iso)
      (catch #t
        (lambda () (timestamp->utc-posix-time (iso-8601->timestamp iso)))
        (lambda _ #f)
      ) ;catch
    ) ;define

    (define (%add-usage! stats usage)
      (let ((tokens (pi-session-stats-tokens stats)))
        (pi-session-token-stats-add-usage! tokens usage)
        (pi-session-stats-cost-set! stats
          (+ (pi-session-stats-cost stats) (%ref (%ref usage 'cost '()) 'total 0.0))
        ) ;pi-session-stats-cost-set!
      ) ;let
    ) ;define

    ;; 记录 assistant 消息使用的模型：去重并保持首次出现顺序，#f/空串忽略
    (define (%record-model! stats model)
      (when (and (string? model) (not (string-null? model)))
        (unless (member model (pi-session-stats-models stats))
          (pi-session-stats-models-set! stats
            (append (pi-session-stats-models stats) (list model))
          ) ;pi-session-stats-models-set!
        ) ;unless
      ) ;when
    ) ;define

    (define (%collect-message! stats msg entry-timestamp)
      (let ((role (%ref msg 'role "")))
        (cond
         ((equal? role "user")
          (pi-session-stats-user-messages-set! stats
            (+ (pi-session-stats-user-messages stats) 1)
          ) ;pi-session-stats-user-messages-set!
         ) ;
         ((equal? role "assistant")
          (pi-session-stats-assistant-messages-set! stats
            (+ (pi-session-stats-assistant-messages stats) 1)
          ) ;pi-session-stats-assistant-messages-set!
          (pi-session-stats-tool-calls-set! stats
            (+ (pi-session-stats-tool-calls stats)
              (count (lambda (block) (equal? (%ref block 'type "") "toolCall"))
                (%content-list (%ref msg 'content '()))
              ) ;count
            ) ;+
          ) ;pi-session-stats-tool-calls-set!
          (%add-usage! stats (%ref msg 'usage '()))
          (%record-model! stats (%ref msg 'model #f))
         ) ;
         ((equal? role "toolResult")
          (pi-session-stats-tool-results-set! stats
            (+ (pi-session-stats-tool-results stats) 1)
          ) ;pi-session-stats-tool-results-set!
         ) ;
        ) ;cond
        ;; 更新会话时长上界：取最后一条条目的 timestamp 与头部起始时间之差
        (when (string? entry-timestamp)
          (let ((secs (%iso->seconds entry-timestamp)))
            (when (number? secs)
              (pi-session-stats-duration-seconds-set! stats secs)
            ) ;when
          ) ;let
        ) ;when
      ) ;let
    ) ;define

    (define (pi-get-session-stats file-path)
      (let* ((entries (if (and file-path (file-exists? file-path))
                        (pi-read-session-entries file-path)
                        '()
                      ) ;if
             ) ;entries
             (stats (make-pi-session-stats file-path
                      #f
                      #f
                      0
                      0
                      0
                      0
                      0
                      (make-pi-session-token-stats 0 0 0 0)
                      0
                      '()
                      #f
                    ) ;make-pi-session-stats
             ) ;stats
            ) ;
        (for-each
          (lambda (entry)
            (let ((type (%ref entry 'type "")))
              (cond ((equal? type "session")
                     (pi-session-stats-session-id-set! stats (%ref entry 'id #f))
                    ) ;
                    ((equal? type "session_info")
                     (pi-session-stats-session-name-set! stats (%ref entry 'name #f))
                    ) ;
                    ((equal? type "message")
                     (pi-session-stats-total-messages-set! stats
                       (+ (pi-session-stats-total-messages stats) 1)
                     ) ;pi-session-stats-total-messages-set!
                     (%collect-message! stats (%ref entry 'message '()) (%ref entry 'timestamp #f))
                    ) ;
              ) ;cond
            ) ;let
          ) ;lambda
          entries
        ) ;for-each
        ;; 时长 = 最后一条条目时刻 - 头部起始时刻
        (let ((start-secs
                (and (pair? entries)
                  (equal? (%ref (car entries) 'type "") "session")
                  (%iso->seconds (%ref (car entries) 'timestamp #f))
                ) ;and
              ) ;start-secs
              (end-secs (pi-session-stats-duration-seconds stats))
             ) ;
          (pi-session-stats-duration-seconds-set! stats
            (if (and (number? start-secs) (number? end-secs))
              (max 0 (- end-secs start-secs))
              #f
            ) ;if
          ) ;pi-session-stats-duration-seconds-set!
        ) ;let
        stats
      ) ;let*
    ) ;define

    (define (%comma-number n)
      (let* ((text (number->string n))
             (len (string-length text))
             (first-len
               (let ((r (remainder len 3)))
                 (if (zero? r) 3 r)
               ) ;let
             ) ;first-len
            ) ;
        (string-join
          (cons (substring text 0 first-len)
            (map (lambda (pos) (substring text pos (+ pos 3)))
              (iota (quotient (- len first-len) 3) first-len 3)
            ) ;map
          ) ;cons
          ","
        ) ;string-join
      ) ;let*
    ) ;define

    (define (%fixed n digits)
      (let* ((scale (expt 10 digits))
             (scaled (inexact->exact (round (* n scale))))
             (negative? (< scaled 0))
             (magnitude (abs scaled))
             (integer-part (quotient magnitude scale))
             (fraction-part (remainder magnitude scale))
             (fraction
               (if (zero? digits)
                 ""
                 (string-append "." (string-pad (number->string fraction-part) digits #\0))
               ) ;if
             ) ;fraction
            ) ;
        (string-append (if negative? "-" "") (number->string integer-part) fraction)
      ) ;let*
    ) ;define

    (define (pi-format-token-count count)
      (let ((c (inexact->exact (round (or count 0)))))
        (cond ((< c 1000) (number->string c))
              ((< c 10000) (string-append (%fixed (/ c 1000.0) 1) "k"))
              ((< c 1000000)
               (string-append
                 (number->string (inexact->exact (round (/ c 1000.0))))
                 "k"
               ) ;string-append
              ) ;
              (else (string-append (%fixed (/ c 1000000.0) 1) "M"))
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-calculate-cache-hit-rate . args)
      (let* ((triplet
               (cond ((null? args) '(0 0 0))
                     ((= (length args) 1)
                      (let ((arg (car args)))
                        (cond ((pi-session-token-stats? arg)
                               (list (pi-session-token-stats-input arg)
                                 (pi-session-token-stats-cache-read arg)
                                 (pi-session-token-stats-cache-write arg)
                               ) ;list
                              ) ;
                              ((pair? arg)
                               (list (%ref arg 'input 0) (%ref arg 'cacheRead 0) (%ref arg 'cacheWrite 0))
                              ) ;
                              (else '(0 0 0))
                        ) ;cond
                      ) ;let
                     ) ;
                     ((>= (length args) 3) (list (car args) (cadr args) (caddr args)))
                     (else '(0 0 0))
               ) ;cond
             ) ;triplet
             (in (car triplet))
             (c-read (cadr triplet))
             (c-write (caddr triplet))
             (prompt-tokens (+ in c-read c-write))
            ) ;
        (if (and (> prompt-tokens 0) (> (+ c-read c-write) 0))
          (* 100.0 (/ c-read prompt-tokens))
          #f
        ) ;if
      ) ;let*
    ) ;define

    (define (pi-format-token-stats tokens . rest)
      (let* ((latest-hit-rate (if (pair? rest) (car rest) #f))
             (in (if (pi-session-token-stats? tokens)
                   (pi-session-token-stats-input tokens)
                   (%ref tokens 'input 0)
                 ) ;if
             ) ;in
             (out (if (pi-session-token-stats? tokens)
                    (pi-session-token-stats-output tokens)
                    (%ref tokens 'output 0)
                  ) ;if
             ) ;out
             (c-read (if (pi-session-token-stats? tokens)
                       (pi-session-token-stats-cache-read tokens)
                       (%ref tokens 'cacheRead 0)
                     ) ;if
             ) ;c-read
             (c-write (if (pi-session-token-stats? tokens)
                        (pi-session-token-stats-cache-write tokens)
                        (%ref tokens 'cacheWrite 0)
                      ) ;if
             ) ;c-write
             (parts '())
            ) ;
        (when (> in 0)
          (set! parts (cons (string-append "↑" (pi-format-token-count in)) parts))
        ) ;when
        (when (> out 0)
          (set! parts (cons (string-append "↓" (pi-format-token-count out)) parts))
        ) ;when
        (when (> c-read 0)
          (set! parts (cons (string-append "R" (pi-format-token-count c-read)) parts))
        ) ;when
        (when (> c-write 0)
          (set! parts (cons (string-append "W" (pi-format-token-count c-write)) parts))
        ) ;when
        (when (and (or (> c-read 0) (> c-write 0)) (number? latest-hit-rate))
          (set! parts (cons (string-append "CH" (%fixed latest-hit-rate 1) "%") parts))
        ) ;when
        (string-join (reverse parts) " ")
      ) ;let*
    ) ;define

    (define (pi-format-session-stats stats)
      (let* ((name (pi-session-stats-session-name stats))
             (file (pi-session-stats-session-file stats))
             (id (pi-session-stats-session-id stats))
             (tokens (pi-session-stats-tokens stats))
             (input (pi-session-token-stats-input tokens))
             (output (pi-session-token-stats-output tokens))
             (cache-read (pi-session-token-stats-cache-read tokens))
             (cache-write (pi-session-token-stats-cache-write tokens))
             (prompt-tokens (+ input cache-read cache-write))
             (cost (pi-session-stats-cost stats))
             (lines
               (append (list "Session Info" "")
                 (if name (list (string-append "Name: " name)) '())
                 (list (string-append "File: " (or file "In-memory"))
                   (string-append "ID: " (or id "Unavailable"))
                   ""
                   "Messages"
                   (string-append "Total: "
                     (number->string (pi-session-stats-total-messages stats))
                   ) ;string-append
                   (string-append "User: " (number->string (pi-session-stats-user-messages stats)))
                   (string-append "Assistant: "
                     (number->string (pi-session-stats-assistant-messages stats))
                   ) ;string-append
                   (string-append "Tools: "
                     (number->string (pi-session-stats-tool-calls stats))
                     " calls, "
                     (number->string (pi-session-stats-tool-results stats))
                     " results"
                   ) ;string-append
                   ""
                   "Tokens"
                   (string-append "Input: " (%comma-number prompt-tokens))
                 ) ;list
                 (if (and (> prompt-tokens 0) (> (+ cache-read cache-write) 0))
                   (list
                     (string-append "  Cached: "
                       (%comma-number cache-read)
                       " ("
                       (%fixed (* 100.0 (/ cache-read prompt-tokens)) 1)
                       "%)"
                     ) ;string-append
                     (string-append "  Uncached: "
                       (%comma-number (+ input cache-write))
                       (if (> cache-write 0)
                         (string-append " (" (%comma-number cache-write) " written to cache)")
                         ""
                       ) ;if
                     ) ;string-append
                   ) ;list
                   '()
                 ) ;if
                 (list (string-append "Output: " (%comma-number output))
                   (string-append "Total: " (%comma-number (pi-session-token-stats-total tokens)))
                 ) ;list
                 (if (> cost 0) (list "" "Cost" (string-append "Total: $" (%fixed cost 3))) '())
               ) ;append
             ) ;lines
            ) ;
        (string-join lines "\n")
      ) ;let*
    ) ;define

    ;; 时长格式化：秒→ 便于阅读的 “Xh Ym Zs” / “Ym Zs” / "Zs"；不足 1 秒记为 “0s”
    (define (%format-duration seconds)
      (let* ((total (inexact->exact (floor (max 0 seconds))))
             (h (quotient total 3600))
             (rem (remainder total 3600))
             (m (quotient rem 60))
             (s (remainder rem 60))
            ) ;
        (cond ((> h 0)
               (string-append (number->string h)
                 "h "
                 (number->string m)
                 "m "
                 (number->string s)
                 "s"
               ) ;string-append
              ) ;
              ((> m 0) (string-append (number->string m) "m " (number->string s) "s"))
              (else (string-append (number->string s) "s"))
        ) ;cond
      ) ;let*
    ) ;define

    ;; 退出时一行式统计摘要：时长 / 轮次 / 人类消息 / token / 缓存 / 模型
    ;; 字段缺失（如内存会话或无消息）时以 “-” 占位，保持输出稳定
    (define (pi-format-session-summary stats)
      (let* ((tokens (pi-session-stats-tokens stats))
             (cache-read (pi-session-token-stats-cache-read tokens))
             (cache-write (pi-session-token-stats-cache-write tokens))
             (duration (pi-session-stats-duration-seconds stats))
             (models (pi-session-stats-models stats))
             (parts
               (list (string-append "时长: "
                       (if (number? duration) (%format-duration duration) "-")
                     ) ;string-append
                 (string-append "轮次: "
                   (number->string (pi-session-stats-assistant-messages stats))
                 ) ;string-append
                 (string-append "消息: "
                   (number->string (pi-session-stats-user-messages stats))
                 ) ;string-append
                 (string-append "token: "
                   (pi-format-token-count (pi-session-token-stats-total tokens))
                 ) ;string-append
                 (string-append "缓存: "
                   (if (> (+ cache-read cache-write) 0) (pi-format-token-count cache-read) "0")
                 ) ;string-append
                 (string-append "模型: " (if (pair? models) (string-join models ", ") "-"))
               ) ;list
             ) ;parts
            ) ;
        (string-join parts "  ")
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
