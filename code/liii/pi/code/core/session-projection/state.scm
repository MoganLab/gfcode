;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;;; 投影状态导出：从会话路径提取 thinkingLevel 与 model。
;; 从投影入口拆出，避免投影主库超过单文件行数限制；纯函数，不读文件、不写日志。
(define-library (liii pi code core session-projection state)
  (import (scheme base)
    (liii string)
    (liii pi ai message)
    (liii pi code core session-entry)
  ) ;import
  (export pi-collect-projection-state)
  (begin
    (define (%ref obj key)
      (let* ((str-key (if (symbol? key) (symbol->string key) key))
             (sym-key (if (string? key) (string->symbol key) key))
             (pair (or (assoc str-key obj) (assoc sym-key obj)))
            ) ;
        (if pair (cdr pair) #f)
      ) ;let*
    ) ;define

    (define (%entry-id entry)
      (let* ((se (or (json->pi-session-entry entry) entry))
             (id (if (pi-session-entry? se) (pi-session-entry-id se) (%ref entry "id")))
            ) ;
        (and (string? id) (not (string-null? id)) id)
      ) ;let*
    ) ;define

    (define (%last-path-entry-of-type path type)
      (let loop
        ((rest (reverse path)))
        (cond ((null? rest) #f)
              (else
                (let ((se (or (json->pi-session-entry (car rest)) (car rest))))
                  (if (equal? (pi-session-entry-type se) type) (car rest) (loop (cdr rest)))
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (%state-field entry keys)
      (let ((obj (if (pi-session-state-entry? entry) (pi-session-state-entry-fields entry) entry)
            ) ;obj
           ) ;
        (let loop
          ((rest keys))
          (cond ((null? rest) #f)
                (else
                  (let ((v (%ref obj (car rest))))
                    (if (string? v) v (loop (cdr rest)))
                  ) ;let
                ) ;else
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    (define (%last-model-source path)
      (let loop
        ((rest (reverse path)))
        (cond ((null? rest) #f)
              (else
                (let ((se (or (json->pi-session-entry (car rest)) (car rest))))
                  (cond ((equal? (pi-session-entry-type se) "model_change") (car rest))
                        ((and (pi-session-message-entry? se)
                           (not (pi-session-message-entry-temporary-model? se))
                           (let ((m (pi-session-message-entry-message se)))
                             (or (pi-assistant-message? m)
                               (and (pair? m) (equal? (%ref m "role") "assistant"))
                             ) ;or
                           ) ;let
                         ) ;and
                         (car rest)
                        ) ;
                        (else (loop (cdr rest)))
                  ) ;cond
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (%model-source-type entry)
      (let ((se (or (json->pi-session-entry entry) entry)))
        (cond ((equal? (pi-session-entry-type se) "model_change") "model_change")
              ((pi-session-message-entry? se) "assistant")
              (else #f)
        ) ;cond
      ) ;let
    ) ;define

    (define (%last-model-intent path)
      (let loop
        ((rest (reverse path)))
        (cond ((null? rest) #f)
              (else
                (let ((se (or (json->pi-session-entry (car rest)) (car rest))))
                  (if (equal? (pi-session-entry-type se) "model_change")
                    (car rest)
                    (loop (cdr rest))
                  ) ;if
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (%model-intent-value entry)
      (let* ((provider (and entry (%model-field entry '("provider") '("provider"))))
             (model-id (and entry (%model-field entry '("modelId" "model-id") '("model"))))
            ) ;
        (and (or provider model-id)
          (append (if provider (list (cons 'provider provider)) '())
            (if model-id (list (cons 'modelId model-id)) '())
          ) ;append
        ) ;and
      ) ;let*
    ) ;define

    (define (%model-field entry type-keys message-keys)
      (let ((se (or (json->pi-session-entry entry) entry)))
        (if (pi-session-message-entry? se)
          (let ((m (pi-session-message-entry-message se)))
            (if (pi-assistant-message? m)
              (let ((k (car message-keys)))
                (cond
                 ((equal? k "provider")
                  (let ((v (pi-assistant-message-provider m)))
                    (and (string? v) v)
                  ) ;let
                 ) ;
                 ((equal? k "model")
                  (let ((v (pi-assistant-message-model m)))
                    (and (string? v) v)
                  ) ;let
                 ) ;
                 (else #f)
                ) ;cond
              ) ;let
              (%state-field m message-keys)
            ) ;if
          ) ;let
          (%state-field se type-keys)
        ) ;if
      ) ;let
    ) ;define

    (define (pi-collect-projection-state path)
      (let* ((thinking-entry (%last-path-entry-of-type path "thinking_level_change"))
             (model-entry (%last-model-source path))
             (thinking-level (and thinking-entry (%state-field thinking-entry '("thinkingLevel"
                                                                                "level")))
             ) ;thinking-level
             (thinking-entry-id (and thinking-level (%entry-id thinking-entry)))
             (provider (and model-entry (%model-field model-entry '("provider") '("provider")))
             ) ;provider
             (model-id (and model-entry (%model-field model-entry '("modelId"
                                                                    "model-id") '("model")))
             ) ;model-id
             (model-source (and model-entry (%model-source-type model-entry)))
             (model-intent (%model-intent-value (%last-model-intent path)))
             (model
               (and (or provider model-id)
                 (append (if provider (list (cons 'provider provider)) '())
                   (if model-id (list (cons 'modelId model-id)) '())
                 ) ;append
               ) ;and
             ) ;model
             (model-entry-id (and model model-entry (%entry-id model-entry)))
            ) ;
        (if (and (not thinking-level) (not model))
          #f
          (list (cons 'thinkingLevel thinking-level)
            (cons 'thinkingLevelEntryId thinking-entry-id)
            (cons 'model model)
            (cons 'modelEntryId model-entry-id)
            (cons 'modelSource model-source)
            (cons 'modelIntent model-intent)
          ) ;list
        ) ;if
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
