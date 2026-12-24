;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;;; context_edit 应用：在压缩裁剪后的条目上删除或替换目标消息。
;; 从投影入口拆出，避免投影主库超过单文件行数限制；纯函数，不读文件、不写日志。
(define-library (liii pi code core session-projection context-edit)
  (import (scheme base) (liii string) (liii json))
  (export pi-apply-context-edits)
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
      (let ((id (%ref entry "id")))
        (and (string? id) (not (string-null? id)) id)
      ) ;let
    ) ;define

    (define (%delete-edit? replacement)
      (or (not replacement) (json-null? replacement))
    ) ;define

    (define (%replacement-content replacement)
      (and (pair? replacement) (%ref replacement "content"))
    ) ;define

    (define (%block-array? content)
      (and (or (vector? content) (list? content))
        (let loop
          ((rest (if (vector? content) (vector->list content) content)))
          (cond ((null? rest) #t)
                (else
                  (let ((block (car rest)))
                    (and (pair? block)
                      (let ((t (%ref block "type")))
                        (and (string? t) (not (string-null? t)) (loop (cdr rest)))
                      ) ;let
                    ) ;and
                  ) ;let
                ) ;else
          ) ;cond
        ) ;let
      ) ;and
    ) ;define

    (define (%applicable-replacement? replacement)
      (let ((content (%replacement-content replacement)))
        (or (string? content) (%block-array? content))
      ) ;let
    ) ;define

    (define (%collect-context-edits context-entries)
      (let loop
        ((rest context-entries) (edits '()))
        (cond ((null? rest) edits)
              ((equal? (%ref (car rest) "type") "context_edit")
               (let ((target-id (%ref (car rest) "targetId")))
                 (loop (cdr rest)
                   (if (and (string? target-id) (not (string-null? target-id)))
                     (cons (cons target-id (%ref (car rest) "replacement")) edits)
                     edits
                   ) ;if
                 ) ;loop
               ) ;let
              ) ;
              (else (loop (cdr rest) edits))
        ) ;cond
      ) ;let
    ) ;define

    (define (%entry-by-id context-entries id)
      (let loop
        ((rest context-entries))
        (cond ((null? rest) #f)
              ((equal? (%entry-id (car rest)) id) (car rest))
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%alist-set alist key val)
      (let* ((str-key (if (symbol? key) (symbol->string key) key))
             (sym-key (if (string? key) (string->symbol key) key))
             (pair (or (assoc str-key alist) (assoc sym-key alist)))
            ) ;
        (if pair
          (map
            (lambda (p) (if (eq? p pair) (cons (car p) val) p))
            alist
          ) ;map
          (cons (cons str-key val) alist)
        ) ;if
      ) ;let*
    ) ;define

    (define (%replacement->content role replacement)
      (let* ((content (%replacement-content replacement))
             (content (if (vector? content) (vector->list content) content))
            ) ;
        (if (and (string? content) (not (equal? role "user")))
          (list (list (cons "type" "text") (cons "text" content)))
          content
        ) ;if
      ) ;let*
    ) ;define

    (define (%editable-type? type)
      (or (equal? type "message") (equal? type "custom_message"))
    ) ;define

    (define (%replace-entry-content entry replacement)
      (if (equal? (%ref entry "type") "custom_message")
        (%alist-set entry "content" (%replacement-content replacement))
        (%replace-message-content entry replacement)
      ) ;if
    ) ;define

    (define (%replace-message-content entry replacement)
      (let* ((msg (%ref entry "message"))
             (role (and (pair? msg) (%ref msg "role")))
             (content (%replacement->content role replacement))
             (msg (if (pair? msg)
                    (%alist-set msg "content" content)
                    (list (cons "content" content))
                  ) ;if
             ) ;msg
            ) ;
        (%alist-set entry "message" msg)
      ) ;let*
    ) ;define

    (define (%apply-context-edits context-entries edits)
      (let loop
        ((rest context-entries) (acc '()))
        (if (null? rest)
          (reverse acc)
          (let* ((entry (car rest))
                 (type (%ref entry "type"))
                 (edit
                   (let ((id (%entry-id entry)))
                     (and id (assoc id edits))
                   ) ;let
                 ) ;edit
                 (replacement (and edit (cdr edit)))
                ) ;
            (cond ((equal? type "context_edit") (loop (cdr rest) acc))
                  ((and edit (%editable-type? type) (%delete-edit? replacement))
                   (loop (cdr rest) acc)
                  ) ;
                  ((and edit (%editable-type? type) (%applicable-replacement? replacement))
                   (loop (cdr rest) (cons (%replace-entry-content entry replacement) acc))
                  ) ;
                  (else (loop (cdr rest) (cons entry acc)))
            ) ;cond
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (%ignored-edit-ids context-entries edits)
      (let loop
        ((rest (reverse edits)) (acc '()))
        (if (null? rest)
          (reverse acc)
          (let* ((edit (car rest))
                 (id (car edit))
                 (replacement (cdr edit))
                 (entry (%entry-by-id context-entries id))
                 (ignored
                   (or (not entry)
                     (not (%editable-type? (%ref entry "type")))
                     (and (not (%delete-edit? replacement))
                       (not (%applicable-replacement? replacement))
                     ) ;and
                   ) ;or
                 ) ;ignored
                ) ;
            (loop (cdr rest) (if (and ignored (not (member id acc))) (cons id acc) acc))
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (pi-apply-context-edits context-entries)
      (let* ((edits (%collect-context-edits context-entries))
             (ignored (%ignored-edit-ids context-entries edits))
            ) ;
        (values (%apply-context-edits context-entries edits) ignored)
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
