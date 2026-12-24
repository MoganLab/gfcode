;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 会话历史重建：把目标会话当前有效分支的条目转换为可见的 TUI 卡片。
;;
;; 展示与模型上下文共用同一套投影语义（当前分支、压缩裁剪、context_edit）：
;; 条目集合由 (liii pi code core session-projection) 的
;; pi-build-session-context-entries 给出，本库只做"条目 → 卡片"的转换，
;; 不另写一套只供显示、会与模型恢复规则分叉的 JSONL 遍历算法。
;;
;; 重建是只读的：不重放 agent 事件、不重新执行工具、不发送模型请求，
;; 也不追加或改写会话条目。
(define-library (gfcode app interactive app-history)
  (export pi-history-build-cards pi-app-rebuild-history!)
  (import (scheme base)
    (scheme file)
    (liii string)
    (liii list)
    (liii tui)
    (liii pi code core session-projection)
    (liii pi code core compaction session)
    (gfcode app interactive state)
    (gfcode app interactive app-markdown)
    (gfcode app interactive render)
    (gfcode app interactive views)
    (gfcode app interactive bash)
    (only (gfcode app interactive app-tool-timer) %pi-app-tool-pending-bash-sync!)
  ) ;import
  (begin

    (define (%ref obj key)
      (let* ((str-key (if (symbol? key) (symbol->string key) key))
             (sym-key (if (string? key) (string->symbol key) key))
             (pair (or (assoc str-key obj) (assoc sym-key obj)))
            ) ;
        (if pair (cdr pair) #f)
      ) ;let*
    ) ;define

    (define (%json-true? v)
      (or (eq? #t v) (eq? v 'true))
    ) ;define

    (define (%safe-ref obj key)
      (if (and (pair? obj) (list? obj)) (%ref obj key) #f)
    ) ;define

    (define (%blocks content)
      (cond ((vector? content) (vector->list content))
            ((list? content) content)
            (else '())
      ) ;cond
    ) ;define

    (define (%block-type block)
      (let ((t (%safe-ref block "type")))
        (if (string? t) t "")
      ) ;let
    ) ;define

    (define (%block-text block)
      (let ((t (%safe-ref block "text")))
        (if (string? t)
          t
          (let ((th (%safe-ref block "thinking")))
            (if (string? th) th "")
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (%content-text content)
      (cond ((string? content) content)
            (else
              (let ((texts
                      (filter
                        (lambda (b) (and (pair? b) (string? (%block-text b))))
                        (%blocks content)
                      ) ;filter
                    ) ;texts
                   ) ;
                (string-join (map (lambda (b) (%block-text b)) texts) "\n")
              ) ;let
            ) ;else
      ) ;cond
    ) ;define

    (define %history-compacted-label
      "[compacted] Earlier messages were replaced by this summary:\n\n"
    ) ;define

    (define %history-missing-result "Tool result not found in session history")

    (define (%collect-tool-results entries)
      (let loop
        ((rest entries) (acc '()))
        (if (null? rest)
          (reverse acc)
          (let* ((entry (car rest))
                 (msg (%safe-ref entry "message"))
                 (role (and (list? msg) (%safe-ref msg "role")))
                 (id (and (list? msg) (%safe-ref msg "toolCallId")))
                ) ;
            (if (and (equal? role "toolResult") (string? id))
              (loop (cdr rest)
                (if (assoc id acc)
                  acc
                  (let ((value (list (%content-text (%safe-ref msg "content"))
                                 (%json-true? (%safe-ref msg "isError"))
                                 (%safe-ref msg "details")
                               ) ;list
                        ) ;value
                       ) ;
                    (cons (cons id value) acc)
                  ) ;let
                ) ;if
              ) ;loop
              (loop (cdr rest) acc)
            ) ;if
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (%make-thinking-card text hidden)
      (let ((lines (string-split text "\n")))
        (let ((card (make-thinking-card (car lines) hidden)))
          (for-each (lambda (line) (thinking-card-append-line! card line)) (cdr lines))
          card
        ) ;let
      ) ;let
    ) ;define

    (define (%history-tool-result text err? details)
      (if details
        `((content . #(((type . "text") (text . ,text))))
          (isError . ,(if err? 'true 'false))
          (details . ,details))
        text
      ) ;if
    ) ;define

    (define (%make-history-tool-card block results tools-expanded?)
      (let* ((id (%safe-ref block "id"))
             (name (%safe-ref block "name"))
             (args (%safe-ref block "arguments"))
             (res (and (string? id) (assoc id results)))
            ) ;
        (if (not (string? id))
          #f
          (let* ((text (if res (cadr res) %history-missing-result))
                 (err? (if res (caddr res) #t))
                 (details (and res (cadddr res)))
                 (result (%history-tool-result text err? details))
                 (card (make-tool-card (if (string? name) name "tool")
                         args
                         (if err? 'error 'success)
                         result
                       ) ;make-tool-card
                 ) ;card
                ) ;
            (tool-card-set-expanded! card tools-expanded?)
            (cons card id)
          ) ;let*
        ) ;if
      ) ;let*
    ) ;define

    (define (%assistant-block-pairs block results hide-thinking? tools-expanded?)
      (let ((type (%block-type block)))
        (cond
         ((equal? type "text")
          (let ((text (%block-text block)))
            (if (string-null? text) '() (list (cons (make-assistant-card text) #f)))
          ) ;let
         ) ;
         ((equal? type "thinking")
          (let ((text (%block-text block)))
            (if (string-null? text)
              '()
              (list (cons (%make-thinking-card text hide-thinking?) #f))
            ) ;if
          ) ;let
         ) ;
         ((equal? type "toolCall")
          (let ((pair (%make-history-tool-card block results tools-expanded?)))
            (if pair (list pair) '())
          ) ;let
         ) ;
         (else '())
        ) ;cond
      ) ;let
    ) ;define

    (define (%bash-pairs msg tools-expanded?)
      (let ((command (%safe-ref msg "command"))
            (output (%safe-ref msg "output"))
            (code (%safe-ref msg "exitCode"))
            (excluded? (%json-true? (%safe-ref msg "excludeFromContext")))
           ) ;
        (if (not (string? command))
          '()
          (let ((card (make-bash-card command :expanded? tools-expanded? :excluded? excluded?))
               ) ;
            (bash-card-set-output! card (if (string? output) output ""))
            (bash-card-set-complete! card (if (number? code) code 0))
            (list (cons card #f))
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (%message-pairs msg results hide-thinking? tools-expanded?)
      (let ((role (%safe-ref msg "role")))
        (cond
         ((equal? role "user")
          (let ((text (%content-text (%safe-ref msg "content"))))
            (if (string-null? text) '() (list (cons (make-user-card text) #f)))
          ) ;let
         ) ;
         ((equal? role "assistant")
          (apply append
            (map (lambda (block)
                   (%assistant-block-pairs block results hide-thinking? tools-expanded?)
                 ) ;lambda
              (%blocks (%ref msg "content"))
            ) ;map
          ) ;apply
         ) ;
         ((equal? role "bashExecution") (%bash-pairs msg tools-expanded?))
         (else '())
        ) ;cond
      ) ;let
    ) ;define

    (define (%entry-pairs entry results hide-thinking? tools-expanded?)
      (let ((type (%safe-ref entry "type")))
        (cond
         ((equal? type "compaction")
          (let ((summary (%safe-ref entry "summary")))
            (if (string? summary)
              (list (cons (make-assistant-card (string-append %history-compacted-label summary)) #f)
              ) ;list
              '()
            ) ;if
          ) ;let
         ) ;
         ((equal? type "message")
          (let ((msg (%safe-ref entry "message")))
            (if (list? msg) (%message-pairs msg results hide-thinking? tools-expanded?) '())
          ) ;let
         ) ;
         (else '())
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-history-build-cards entries hide-thinking? tools-expanded?)
      (let* ((results (%collect-tool-results entries))
             (pairs
               (apply append
                 (map (lambda (entry) (%entry-pairs entry results hide-thinking? tools-expanded?))
                   entries
                 ) ;map
               ) ;apply
             ) ;pairs
            ) ;
        (values (map car pairs)
          (let loop
            ((rest pairs) (acc '()))
            (if (null? rest)
              (reverse acc)
              (let ((pair (car rest)))
                (loop (cdr rest) (if (cdr pair) (cons (cons (cdr pair) (car pair)) acc) acc))
              ) ;let
            ) ;if
          ) ;let
        ) ;values
      ) ;let*
    ) ;define

    (define (pi-app-rebuild-history! app session-file)
      (and (string? session-file)
        (file-exists? session-file)
        (catch #t
          (lambda ()
            (let* ((entries (pi-read-session-entries session-file)))
              (let-values (((ctx-entries _state _diagnostics) (pi-build-session-context-entries entries)))
                (let-values (((cards index)
                              (pi-history-build-cards ctx-entries
                                (pi-app-hide-thinking? app)
                                (pi-app-tools-expanded? app)
                              ) ;pi-history-build-cards
                             ) ;
                            ) ;
                  (%markdown-reset! app (reverse cards))
                  (%pi-app-diff-run-set! app #f)
                  (container-clear! (%pi-app-chat app))
                  (for-each (lambda (card) (container-add! (%pi-app-chat app) card)) cards)
                  (%pi-app-history-count-set! app (length cards))
                  (%pi-app-tool-cards-set! app index)
                  (%pi-app-tool-pending-bash-sync! app)
                  (%pi-app-thinking-card-set! app #f)
                  (%pi-app-assistant-card-set! app #f)
                  (%pi-app-bash-cards-set! app '())
                  (pi-app-selection-clear! app)
                  (scroll-view-invalidate! (pi-app-scroll-view app))
                  (pi-app-scroll-bottom! app)
                  #t
                ) ;let-values
              ) ;let-values
            ) ;let*
          ) ;lambda
          (lambda args #f)
        ) ;catch
      ) ;and
    ) ;define

  ) ;begin
) ;define-library
