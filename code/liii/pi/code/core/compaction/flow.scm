;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core compaction flow)
  (import (scheme base)
    (scheme write)
    (liii list)
    (liii date-time)
    (liii string)
    (liii pi ai config model-metadata)
    (liii pi ai models)
    (liii pi ai models meta)
    (liii pi ai providers registry)
    (liii pi code cli args)
    (liii pi code config)
    (liii pi code core session-manager)
    (liii pi code core session-entry)
    (liii pi code core compaction tokens)
    (liii pi code core compaction session)
    (liii pi code core session-projection)
    (liii pi code core extension-notify)
    (liii pi code all-in-one types)
    (liii pi code all-in-one defaults)
    (liii pi code all-in-one loader)
    (liii pi code all-in-one state)
    (liii pi code all-in-one provider)
  ) ;import
  (export pi-format-compaction-summary
    pi-make-compaction-option
    pi-resolve-compaction-window
  ) ;export
  (begin

    (define (%display-stderr msg)
      (let ((p (if (defined? '*stderr*) *stderr* (current-error-port))))
        (display msg p)
        (newline p)
      ) ;let
    ) ;define
    ;; 投影诊断非空时写 stderr，与压缩摘要输出通道一致，不吞掉降级原因
    (define (%warn-projection-diagnostics diag)
      (for-each
        (lambda (p)
          (let ((reason (cdr p)))
            (cond
             ((string? reason)
              (%display-stderr (string-append "projection warning: " (symbol->string (car p)) ": " reason)
              ) ;%display-stderr
             ) ;
             ((pair? reason)
              (%display-stderr (string-append "projection warning: "
                                 (symbol->string (car p))
                                 ": skipped "
                                 (number->string (length reason))
                                 " unknown-type entries"
                               ) ;string-append
              ) ;%display-stderr
             ) ;
             (else #f)
            ) ;cond
          ) ;let
        ) ;lambda
        (or diag '())
      ) ;for-each
    ) ;define

    (define (%persist-compaction-context! cfg sfile state msgs)
      (let* ((write-entry (pi-cfg-ref cfg 'extension-write #f))
             (saved? (pi-cfg-ref cfg 'extension-saved? #f))
             (count (vector-ref state 1))
            ) ;
        (if (procedure? write-entry)
          (for-each
            (lambda (msg)
              (unless (and (procedure? saved?) (saved? msg))
                (write-entry (lambda (id parent ts) (pi-session-message-entry id parent ts msg))
                ) ;write-entry
              ) ;unless
            ) ;lambda
            (drop msgs count)
          ) ;for-each
          (persist-new-messages! sfile (vector-ref state 0) msgs count)
        ) ;if
        (vector-set! state 0 msgs)
        (vector-set! state 1 (length msgs))
      ) ;let*
    ) ;define

    (define (pi-format-compaction-summary result . opt-label)
      (let ((label
              (if (and (pair? opt-label) (string? (car opt-label)))
                (car opt-label)
                "Compacted"
              ) ;if
            ) ;label
            (summarized-count (if (pi-compaction-result? result)
                                (pi-compaction-result-summarized-count result)
                                (cdr (assoc 'summarized-count result))
                              ) ;if
            ) ;summarized-count
            (kept-count (if (pi-compaction-result? result)
                          (pi-compaction-result-kept-count result)
                          (cdr (assoc 'kept-count result))
                        ) ;if
            ) ;kept-count
            (tokens-before (if (pi-compaction-result? result)
                             (pi-compaction-result-tokens-before result)
                             (cdr (assoc 'tokens-before result))
                           ) ;if
            ) ;tokens-before
           ) ;
        (string-append label
          " session: summarized "
          (number->string summarized-count)
          " messages, kept "
          (number->string kept-count)
          ", tokens before "
          (number->string tokens-before)
        ) ;string-append
      ) ;let
    ) ;define

    ;; 解析链中单节点的上下文窗口（模型库优先，回退内置目录与兜底）
    (define (%node-compaction-window node store)
      (let* ((p (chain-node-provider node))
             (m (chain-node-model node))
             (meta
               (and store
                 (catch #t (lambda () (pi-resolve-model-metadata p m store)) (lambda args #f))
               ) ;and
             ) ;meta
            ) ;
        (cond
         ((and meta
            (pi-model-metadata? meta)
            (number? (pi-model-metadata-context-window meta))
          ) ;and
          (pi-model-metadata-context-window meta)
         ) ;
         (else
           (let* ((p-models (cdr (or (assoc p PI_PROVIDER_BUILTIN_MODELS) '(#f))))
                  (entry
                    (find
                      (lambda (e) (equal? (cdr (or (assoc "id" e) '(#f . #f))) m))
                      p-models
                    ) ;find
                  ) ;entry
                 ) ;
             (if entry (cdr (or (assoc "contextWindow" entry) '(#f . 1000000))) 1000000)
           ) ;let*
         ) ;else
        ) ;cond
      ) ;let*
    ) ;define

    ;; 当前模型的上下文窗口：model-meta 为 pi-model-metadata record，
    ;; 兼容 alist 形态（旧会话状态），record 须走访问器读取
    (define (%context-window cfg)
      (let ((meta (pi-cfg-ref cfg 'model-meta)))
        (cond ((pi-model-metadata? meta) (pi-model-metadata-context-window meta))
              ((pair? meta)
               (let ((pair (assoc 'context-window meta)))
                 (if pair (cdr pair) #f)
               ) ;let
              ) ;
              (else #f)
        ) ;cond
      ) ;let
    ) ;define

    ;; 动态计算本次请求前用于自动压缩判定（%auto-compact）的上下文容量：
    ;; 对于 all-in-one 伪模型：
    ;;   1. 若当前链路有已就绪的有效粘性节点（且未处于冷却期），使用该实际节点的上下文窗口；
    ;;   2. 若尚未建立粘性、或粘性节点已进入冷却期（故障被跳过），使用整条链路候选节点的保守窗口（最小值）；
    ;;   3. 杜绝简单硬编码 1M 或沿用过期/故障节点的窗口大小。
    ;; 对于常规供应商模型：直接使用当前模型的 metadata contextWindow。
    (define (pi-resolve-compaction-window cfg)
      (let ((p (pi-cfg-ref cfg 'provider)))
        (if (not (equal? p "all-in-one"))
          (%context-window cfg)
          (let* ((dir (pi-cfg-config-dir cfg))
                 (aio-cfg (all-in-one-load-or-default-config dir))
                 (default-chains (all-in-one-default-chains))
                 (chains (all-in-one-cfg-chains aio-cfg))
                 (chain-id (pi-cfg-ref cfg 'model-id))
                 (chain
                   (and chain-id
                     (or
                       (find (lambda (c) (equal? (chain-def-id c) chain-id)) chains)
                       (find (lambda (c) (equal? (chain-def-id c) chain-id)) default-chains)
                     ) ;or
                   ) ;and
                 ) ;chain
                 (nodes (if chain (chain-def-nodes chain) '()))
                 (store (pi-cfg-ref cfg 'models-store))
                 (conservative-window
                   (if (pair? nodes)
                     (apply min (map (lambda (n) (%node-compaction-window n store)) nodes))
                     (%context-window cfg)
                   ) ;if
                 ) ;conservative-window
                 (sticky-idx (and chain-id (pi-chain-current-sticky-index chain-id)))
                 (now-ms (current-monotonic-millis))
                ) ;
            (cond
             ((and (integer? sticky-idx)
                (>= sticky-idx 0)
                (< sticky-idx (length nodes))
                (not (pi-chain-node-in-cooldown? (list-ref nodes sticky-idx) now-ms aio-cfg))
              ) ;and
              (%node-compaction-window (list-ref nodes sticky-idx) store)
             ) ;
             (else conservative-window)
            ) ;cond
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (%auto-compact cfg sfile state timeout settings window msgs . opt-emit)
      (let* ((estimate (pi-context-token-estimate msgs))
             (tokens (pi-context-token-estimate-tokens estimate))
             (emit (if (pair? opt-emit) (car opt-emit) #f))
            ) ;
        (if (not (pi-should-compact? tokens window settings))
          msgs
          (begin
            (%persist-compaction-context! cfg sfile state msgs)
            (when (procedure? emit)
              (emit 'compaction_start
                (string-append "Automatically compacting " (number->string tokens) " tokens")
              ) ;emit
            ) ;when
            (guard
              (condition
                (else
                  (when (procedure? emit)
                    (emit 'compaction_error
                      (if (error-object? condition)
                        (error-object-message condition)
                        (object->string condition)
                      ) ;if
                    ) ;emit
                  ) ;when
                  ;; 压缩失败不丢弃当前上下文，也不阻止本轮请求继续。
                  msgs
                ) ;else
              ) ;condition
              (let* ((result (pi-compact-session! cfg sfile settings timeout "auto"))
                     (summary (pi-format-compaction-summary result "Auto-compacted"))
                    ) ;
                (unless (pi-extension-notify?)
                  (%display-stderr summary)
                ) ;unless
                (let*-values (((projection _pstate diag)
                               (pi-build-session-projection (pi-read-session-entries sfile))
                              ) ;
                             ) ;
                  (%warn-projection-diagnostics diag)
                  (vector-set! state 0 projection)
                  (vector-set! state 1 (length projection))
                  (when (procedure? emit)
                    ;; 已压缩，上下文占比改为未知，然后更新状态卡片。
                    (emit 'compaction)
                    (emit 'compaction_done summary)
                  ) ;when
                  projection
                ) ;let*-values
              ) ;let*
            ) ;guard
          ) ;begin
        ) ;if
      ) ;let*
    ) ;define

    (define (%overflow-compact cfg sfile state timeout settings emit msgs)
      (let* ((prepare (pi-cfg-ref cfg 'prepare-request #f))
             (eff-cfg (if (procedure? prepare) (prepare cfg) cfg))
             (total (pi-context-token-estimate-tokens (pi-context-token-estimate msgs)))
             (line (string-append "Context limit reached; compacting "
                     (number->string total)
                     " tokens"
                   ) ;string-append
             ) ;line
            ) ;
        (when (procedure? emit)
          (emit 'compaction_start line)
        ) ;when
        (guard
          (condition
            (else
              (when (procedure? emit)
                (emit 'compaction_error
                  (if (error-object? condition)
                    (error-object-message condition)
                    (object->string condition)
                  ) ;if
                ) ;emit
              ) ;when
              (raise condition)
            ) ;else
          ) ;condition
          ;; 捕获服务端溢出时，先持久化完整上下文再压缩，避免重试遗漏消息。
          (%persist-compaction-context! cfg sfile state msgs)
          (let* ((result (pi-compact-session! eff-cfg sfile settings timeout "context-overflow"))
                 (summary (pi-format-compaction-summary result))
                ) ;
            (let-values (((projection _state diag)
                          (pi-build-session-projection (pi-read-session-entries sfile))
                         ) ;
                        ) ;
              (%warn-projection-diagnostics diag)
              (vector-set! state 0 projection)
              (vector-set! state 1 (length projection))
              (when (procedure? emit)
                (emit 'compaction)
                (emit 'compaction_done summary)
              ) ;when
              projection
            ) ;let-values
          ) ;let*
        ) ;guard
      ) ;let*
    ) ;define

    (define (pi-make-compaction-option parsed cfg sfile state timeout . opt-emit)
      (let* ((config-dir (pi-cfg-config-dir cfg))
             (settings (pi-load-compaction-settings config-dir))
             (enabled (and sfile
                        (not (pi-args-ref parsed 'no-auto-compact))
                        (eq? #t (pi-compaction-settings-enabled settings))
                      ) ;and
             ) ;enabled
             (emit (if (pair? opt-emit) (car opt-emit) #f))
            ) ;
        (and enabled
          (list (cons 'overflow-compactor
                  (lambda (msgs) (%overflow-compact cfg sfile state timeout settings emit msgs))
                ) ;cons
            ;; 自动阈值压缩同样在每轮请求前执行。
            (cons 'compactor
              (lambda (msgs)
                (let* ((prepare (pi-cfg-ref cfg 'prepare-request #f))
                       (eff-cfg (if (procedure? prepare) (prepare cfg) cfg))
                       (window (pi-resolve-compaction-window eff-cfg))
                      ) ;
                  (%auto-compact eff-cfg sfile state timeout settings window msgs emit)
                ) ;let*
              ) ;lambda
            ) ;cons
          ) ;list
        ) ;and
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
