;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 会话路径回溯：从叶子条目沿 parentId 回溯到根，得到根到叶顺序的路径条目。
;; 这是 fork 分支切换与后续投影（1203/1204）的基础。
;; 投影在 1204 的基础上补齐 context_edit（上游 /undo 的存储形式）：
;; 被撤销的目标条目从上下文中删除，被替换的目标只替换 content 而保留 role 与元数据。
;; 编辑的收集与应用在子库 (liii pi code core session-projection context-edit)，
;; 本库只负责在裁剪结果与消息构造之间调用它。
;; 1209 起从完整路径导出会话设置（thinkingLevel 与 model），对应上游
;; buildSessionContext 的第二步；扫描对象是 pi-session-path 的完整路径，
;; 不受 pi-context-entries 裁剪影响（压缩只折叠对话内容，不重置会话设置）。
;; 状态提取在子库 (liii pi code core session-projection state)。
(define-library (liii pi code core session-projection)
  (import (scheme base)
    (liii string)
    (liii list)
    (liii json)
    (liii pi ai message)
    (liii pi code core session-manager)
    (liii pi code core session-projection context-edit)
    (liii pi code core session-projection state)
  ) ;import
  (export pi-session-path pi-context-entries pi-build-session-projection
    pi-build-session-context-entries
  ) ;export
  (begin

    (define (%ref obj key)
      (let* ((str-key (if (symbol? key) (symbol->string key) key))
             (sym-key (if (string? key) (string->symbol key) key))
             (pair (or (assoc str-key obj) (assoc sym-key obj)))
            ) ;
        (if pair (cdr pair) #f)
      ) ;let*
    ) ;define

    (define (%root-parent? parent-id)
      (or (not parent-id)
        (json-null? parent-id)
        (and (string? parent-id) (string-null? parent-id))
      ) ;or
    ) ;define

    (define (%entry-id entry)
      (let ((id (%ref entry "id")))
        (and (string? id) (not (string-null? id)) id)
      ) ;let
    ) ;define

    (define (%build-index entries)
      (let loop
        ((rest entries) (index '()))
        (if (null? rest)
          (reverse index)
          (let* ((entry (car rest))
                 (id (%entry-id entry))
                 (index (if id (%assoc-set index id entry) index))
                ) ;
            (loop (cdr rest) index)
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (%assoc-set alist key val)
      (cons (cons key val) alist)
    ) ;define

    (define (%last-id-entry entries)
      (let loop
        ((rest (reverse entries)))
        (cond ((null? rest) #f)
              ((%entry-id (car rest)) (car rest))
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%index-lookup index id)
      (let ((pair (assoc id index)))
        (and pair (cdr pair))
      ) ;let
    ) ;define

    (define (%walk-leaf-to-root leaf index)
      (let loop
        ((current leaf) (path '()) (visited '()))
        (let* ((id (%entry-id current))
               (visited (if id (cons id visited) visited))
               (parent-id (%ref current "parentId"))
               (found
                 (and (not (%root-parent? parent-id))
                   (cond ((not (string? parent-id)) (list 'type 'nonstring))
                         ((assoc parent-id index) => cdr)
                         (else #f)
                   ) ;cond
                 ) ;and
               ) ;found
              ) ;
          (cond ((%root-parent? parent-id) (values (cons current path) #f))
                ((not (string? parent-id))
                 (values (cons current path)
                   (string-append "invalid parentId: " (%parent->string parent-id))
                 ) ;values
                ) ;
                ((not found)
                 (values (cons current path) (string-append "parentId not found: " parent-id))
                ) ;
                ((member parent-id visited)
                 (values (cons current path) (string-append "parentId cycle at: " parent-id))
                ) ;
                (else (loop found (cons current path) visited))
          ) ;cond
        ) ;let*
      ) ;let
    ) ;define

    (define (%parent->string v)
      (cond ((string? v) v)
            ((symbol? v) (symbol->string v))
            ((number? v) (number->string v))
            (else "unknown")
      ) ;cond
    ) ;define

    (define (pi-session-path entries . opt-leaf-id)
      (let* ((index (%build-index entries))
             (leaf-id (and (pair? opt-leaf-id) (car opt-leaf-id)))
            ) ;
        (cond
         ((and leaf-id (not (assoc leaf-id index))) (values '() "leaf id not found"))
         (else
           (let ((leaf (if leaf-id (%index-lookup index leaf-id) (%last-id-entry entries))))
             (if (not leaf) (values '() #f) (%walk-leaf-to-root leaf index))
           ) ;let
         ) ;else
        ) ;cond
      ) ;let*
    ) ;define

    (define (%kept-id->string v)
      (cond ((string? v) v)
            ((symbol? v) (symbol->string v))
            ((number? v) (number->string v))
            (else "unknown")
      ) ;cond
    ) ;define

    (define (%last-compaction-index path)
      (let ((rev-idx
              (list-index (lambda (e) (equal? (%ref e "type") "compaction")) (reverse path))
            ) ;rev-idx
           ) ;
        (and rev-idx (- (length path) 1 rev-idx))
      ) ;let
    ) ;define

    (define (%kept-start-index path cidx kept-id)
      (and (string? kept-id)
        (list-index
          (lambda (e)
            (and (equal? (%ref e "id") kept-id) (not (equal? (%ref e "type") "compaction")))
          ) ;lambda
          (take path cidx)
        ) ;list-index
      ) ;and
    ) ;define

    (define (%without-old-usage entry)
      (let ((msg (%ref entry "message")))
        (if (and (pair? msg) (equal? (%ref msg "role") "assistant"))
          (cons
            (cons "message" (remove (lambda (p) (member (car p) '("usage" usage))) msg))
            (remove (lambda (p) (member (car p) '("message" message))) entry)
          ) ;cons
          entry
        ) ;if
      ) ;let
    ) ;define

    (define (pi-context-entries path)
      (let ((cidx (%last-compaction-index path)))
        (if (not cidx)
          (values path #f)
          (let* ((compaction (list-ref path cidx))
                 (kept-id (%ref compaction "firstKeptEntryId"))
                 (kept-idx (%kept-start-index path cidx kept-id))
                 (kept-part
                   (cond
                     (kept-idx (map %without-old-usage (drop (take path cidx) kept-idx)))
                     (else '())
                   ) ;cond
                 ) ;kept-part
                 (after-part (drop path (+ cidx 1)))
                 (reason (and (not kept-idx)
                           (string-append "firstKeptEntryId not on path: "
                             (%kept-id->string kept-id)
                             "; kept entries after compaction only"
                           ) ;string-append
                         ) ;and
                 ) ;reason
                ) ;
            (values (cons compaction (append kept-part after-part)) reason)
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define %projection-summary-prefix
      "The conversation history before this point was compacted into the following summary:\n\n<summary>\n"
    ) ;define

    (define %projection-summary-suffix "\n</summary>")

    (define (%known-entry-type? entry)
      (let ((t (%ref entry "type")))
        (and (string? t)
          (or (equal? t "message")
            (equal? t "compaction")
            (equal? t "session")
            (equal? t "custom")
            (equal? t "custom_message")
            (equal? t "context_edit")
            (equal? t "model_change")
            (equal? t "thinking_level_change")
          ) ;or
        ) ;and
      ) ;let
    ) ;define

    (define (%first-compaction-summary context-entries)
      (let loop
        ((rest context-entries))
        (cond ((null? rest) #f)
              ((equal? (%ref (car rest) "type") "compaction") (%ref (car rest) "summary"))
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%summary->string summary)
      (cond ((string? summary) summary)
            ((not summary) "(no summary)")
            ((eq? summary 'null) "(no summary)")
            ((symbol? summary) (symbol->string summary))
            ((number? summary) (number->string summary))
            (else "(no summary)")
      ) ;cond
    ) ;define

    (define (%unknown-types context-entries)
      (let loop
        ((rest context-entries) (acc '()))
        (if (null? rest)
          (reverse acc)
          (let ((t (%ref (car rest) "type")))
            (loop (cdr rest) (if (%known-entry-type? (car rest)) acc (cons t acc)))
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (pi-build-session-context-entries entries . opt-leaf-id)
      (let* ((leaf-id (and (pair? opt-leaf-id) (car opt-leaf-id)))
             (call-path (lambda ()
                          (if leaf-id (pi-session-path entries leaf-id) (pi-session-path entries))
                        ) ;lambda
             ) ;call-path
            ) ;
        (let*-values (((path path-reason) (call-path)))
          (let*-values (((context-entries trim-reason) (pi-context-entries path)))
            (let*-values (((edited-entries ignored-edits) (pi-apply-context-edits context-entries)))
              (let* ((unknown-types (%unknown-types context-entries))
                     (state (pi-collect-projection-state path))
                     (diagnostics (list (cons 'path-reason path-reason)
                                    (cons 'trim-reason trim-reason)
                                    (cons 'skipped-unknown-types unknown-types)
                                    (cons 'ignored-edits ignored-edits)
                                  ) ;list
                     ) ;diagnostics
                    ) ;
                (values edited-entries state diagnostics)
              ) ;let*
            ) ;let*-values
          ) ;let*-values
        ) ;let*-values
      ) ;let*
    ) ;define

    (define (pi-build-session-projection entries . opt-leaf-id)
      (let*-values (((edited-entries state diagnostics)
                     (apply pi-build-session-context-entries entries opt-leaf-id)
                    ) ;
                   ) ;
        (let* ((msgs (apply append (map pi-entry-to-context-messages edited-entries)))
               (summary (%first-compaction-summary edited-entries))
               (msgs
                 (if summary
                   (cons (pi-user-message (string-append %projection-summary-prefix
                                            (%summary->string summary)
                                            %projection-summary-suffix
                                          ) ;string-append
                         ) ;pi-user-message
                     msgs
                   ) ;cons
                   msgs
                 ) ;if
               ) ;msgs
              ) ;
          (values msgs state diagnostics)
        ) ;let*
      ) ;let*-values
    ) ;define

  ) ;begin
) ;define-library
