;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 请求前转录规范化（对应上游 pi-ai 的 api/transform-messages.ts）。
;; 在构建 provider 请求体前统一规范化消息列表，仅作用于请求构建，
;; 不改会话持久化。保证请求前缀跨轮稳定、孤儿 toolCall 不再击穿缓存。
(define-library (liii pi ai transcript)
  (import (scheme base)
    (scheme char)
    (liii string)
    (liii list)
    (liii pi ai config runtime)
    (liii pi ai message)
    (liii pi ai transcript cross-model)
  ) ;import
  (export pi-normalize-transcript pi-transcript-normalize-tool-call-id?)
  (begin

    (define (%val key alist default-val)
      (cond
       ((pi-config? alist)
        (let ((sym-k (if (string? key) (string->symbol key) key)))
          (pi-cfg-ref alist sym-k default-val)
        ) ;let
       ) ;
       ((not (pair? alist)) default-val)
       (else
         (let* ((str-k (if (symbol? key) (symbol->string key) key))
                (sym-k (if (string? key) (string->symbol key) key))
                (p (or (assoc key alist) (assoc str-k alist) (assoc sym-k alist)))
               ) ;
           (if p (cdr p) default-val)
         ) ;let*
       ) ;else
      ) ;cond
    ) ;define

    (define (%msg-role m)
      (cond ((pi-message? m) (pi-message-role m))
            ((pair? m) (%val "role" m ""))
            (else "")
      ) ;cond
    ) ;define

    (define (%extract-leading-digits s)
      (let dl
        ((i 0))
        (cond
         ((and (< i (string-length s)) (char-numeric? (string-ref s i))) (dl (+ i 1)))
         ((> i 0) (string->number (substring s 0 i)))
         (else #f)
        ) ;cond
      ) ;let
    ) ;define

    (define (%gemini-major-version model-id)
      (let* ((s (if (string? model-id) (string-downcase model-id) ""))
             (prefices '("gemini-live-" "gemini-"))
            ) ;
        (let loop
          ((ps prefices))
          (cond ((null? ps) #f)
                ((string-starts? s (car ps))
                 (let ((rest (substring s (string-length (car ps)) (string-length s))))
                   (%extract-leading-digits rest)
                 ) ;let
                ) ;
                (else (loop (cdr ps)))
          ) ;cond
        ) ;let
      ) ;let*
    ) ;define

    (define (pi-transcript-normalize-tool-call-id? config)
      (let ((api (%val "provider-api" config (%val 'provider-api config "")))
            (model-id (%val "model-id" config (%val 'model-id config "")))
           ) ;
        (and (equal? api "google-generative-ai")
          (let ((v (%gemini-major-version model-id)))
            (and (number? v) (>= v 3))
          ) ;let
        ) ;and
      ) ;let
    ) ;define

    (define (%char-legal-for-id? c)
      (or (char-alphabetic? c) (char-numeric? c) (char=? c #\_) (char=? c #\-))
    ) ;define

    (define (%normalize-tool-call-id id)
      (if (not (string? id))
        "tool_call_0"
        (let* ((chars
                 (map (lambda (c) (if (%char-legal-for-id? c) c #\_)) (string->list id))
               ) ;chars
               (res (list->string chars))
              ) ;
          (if (> (string-length res) 64) (substring res 0 64) res)
        ) ;let*
      ) ;if
    ) ;define

    (define (%replace-kv alist key new-val)
      (map
        (lambda (e) (if (equal? (car e) key) (cons key new-val) e))
        alist
      ) ;map
    ) ;define

    (define (%transform-one-block blk normalize? same-model? id-map)
      (let ((nb (pi-transcript-normalize-block blk same-model?)))
        (if (not nb)
          (values #f id-map)
          (if (and normalize? (equal? (%val "type" nb "") "toolCall"))
            (let* ((old-id (%val "id" nb "")) (new-id (%normalize-tool-call-id old-id)))
              (values (%replace-kv nb "id" new-id) (cons (cons old-id new-id) id-map))
            ) ;let*
            (values nb id-map)
          ) ;if
        ) ;if
      ) ;let
    ) ;define

    (define (%transform-assistant-blocks blocks normalize? same-model? id-map)
      (let loop
        ((rest blocks) (acc '()) (m id-map))
        (if (null? rest)
          (values (reverse acc) m)
          (let-values (((new-blk new-m) (%transform-one-block (car rest) normalize? same-model? m)))
            (loop (cdr rest) (if new-blk (cons new-blk acc) acc) new-m)
          ) ;let-values
        ) ;if
      ) ;let
    ) ;define

    (define (%transform-assistant msg normalize? same-model? id-map)
      (let ((stop (%val "stopReason" msg "")))
        (cond ((or (equal? stop "error") (equal? stop "aborted")) (values #f id-map))
              (else
                (let* ((raw-content (%val "content" msg '()))
                       (is-vec? (vector? raw-content))
                       (content (cond ((vector? raw-content) (vector->list raw-content))
                                      ((pair? raw-content) raw-content)
                                      (else '())
                                ) ;cond
                       ) ;content
                      ) ;
                  (let-values (((new-blocks new-map)
                                (%transform-assistant-blocks content normalize? same-model? id-map)
                               ) ;
                              ) ;
                    (let ((final-blocks (if is-vec? (list->vector new-blocks) new-blocks)))
                      (values (%replace-kv msg "content" final-blocks) new-map)
                    ) ;let
                  ) ;let-values
                ) ;let*
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (%transform-tool-result msg normalize? id-map)
      (if (not normalize?)
        (values msg id-map)
        (let* ((old-id (%val "toolCallId" msg "")) (hit (assoc old-id id-map)))
          (if hit
            (values (%replace-kv msg "toolCallId" (cdr hit)) id-map)
            (values msg id-map)
          ) ;if
        ) ;let*
      ) ;if
    ) ;define

    (define (%msg->alist msg)
      (if (pi-message? msg)
        (let ((j (pi-message->json msg)))
          (cond
           ((and (pi-assistant-message? msg) (list? (pi-assistant-message-content msg)))
            (%replace-kv j "content" (vector->list (cdr (assoc "content" j))))
           ) ;
           ((pi-tool-result-message? msg)
            (%replace-kv j "isError" (pi-tool-result-message-is-error msg))
           ) ;
           (else j)
          ) ;cond
        ) ;let
        msg
      ) ;if
    ) ;define

    (define (%transform-one raw-msg normalize? config id-map)
      (let* ((msg (%msg->alist raw-msg)) (role (%msg-role msg)))
        (cond
         ((equal? role "assistant")
          (let ((same-model? (pi-transcript-same-model? msg config)))
            (%transform-assistant msg normalize? same-model? id-map)
          ) ;let
         ) ;
         ((equal? role "toolResult") (%transform-tool-result msg normalize? id-map))
         (else (values msg id-map))
        ) ;cond
      ) ;let*
    ) ;define

    (define (%transform-pass messages normalize? config)
      (let loop
        ((rest messages) (acc '()) (id-map '()))
        (if (null? rest)
          (values (reverse acc) id-map)
          (let-values (((m new-map) (%transform-one (car rest) normalize? config id-map)))
            (loop (cdr rest) (if m (cons m acc) acc) new-map)
          ) ;let-values
        ) ;if
      ) ;let
    ) ;define

    (define (%make-synthetic-tool-result id name)
      (list (cons "role" "toolResult")
        (cons "toolCallId" id)
        (cons "toolName" name)
        (cons "content"
          (list (list (cons "type" "text") (cons "text" "No result provided")))
        ) ;cons
        (cons "isError" #t)
      ) ;list
    ) ;define

    (define (%assistant-tool-calls raw-msg)
      (let ((msg (%msg->alist raw-msg)))
        (if (equal? (%msg-role msg) "assistant")
          (let ((content (%val "content" msg '())))
            (filter
              (lambda (b) (and (pair? b) (equal? (%val "type" b "") "toolCall")))
              (if (vector? content) (vector->list content) content)
            ) ;filter
          ) ;let
          '()
        ) ;if
      ) ;let
    ) ;define

    (define (%flush-pending pending answered acc)
      (let loop
        ((ps pending) (a acc))
        (if (null? ps)
          a
          (let* ((tc (car ps)) (id (%val "id" tc "")))
            (if (member id answered)
              (loop (cdr ps) a)
              (let ((synth (%make-synthetic-tool-result id (%val "name" tc ""))))
                (loop (cdr ps) (cons synth a))
              ) ;let
            ) ;if
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (%orphan-pass messages)
      (let loop
        ((rest messages) (acc '()) (pending '()) (answered '()))
        (if (null? rest)
          (reverse (%flush-pending pending answered acc))
          (let* ((msg (car rest)) (role (%msg-role msg)))
            (cond
             ((equal? role "assistant")
              (let ((flushed (%flush-pending pending answered acc)))
                (loop (cdr rest) (cons msg flushed) (%assistant-tool-calls msg) '())
              ) ;let
             ) ;
             ((equal? role "toolResult")
              (loop (cdr rest)
                (cons msg acc)
                pending
                (cons (%val "toolCallId" msg "") answered)
              ) ;loop
             ) ;
             ((equal? role "user")
              (let ((flushed (%flush-pending pending answered acc)))
                (loop (cdr rest) (cons msg flushed) '() '())
              ) ;let
             ) ;
             (else (loop (cdr rest) (cons msg acc) pending answered))
            ) ;cond
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (pi-normalize-transcript messages config)
      (if (null? messages)
        '()
        (let ((normalize? (pi-transcript-normalize-tool-call-id? config)))
          (let-values (((transformed id-map) (%transform-pass messages normalize? config)))
            (%orphan-pass transformed)
          ) ;let-values
        ) ;let
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
