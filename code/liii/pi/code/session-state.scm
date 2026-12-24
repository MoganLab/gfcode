;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 会话状态（model_change / thinking_level_change）的读取与合并：
;; - pi-load-session-state：启动恢复（--continue / --session-file / --resume）时
;;   从会话投影结果取状态；无恢复来源或 --no-session 时返回 #f
;; - pi-resolve-session-state：按「CLI 显式参数 > 投影状态 > cfg」合并到请求配置，
;;   返回合并后的 cfg 与警告列表；缺失或不可用时保留 cfg
(define-library (liii pi code session-state)
  (import (scheme base)
    (scheme file)
    (liii string)
    (liii list)
    (liii path)
    (liii pi code cli args)
    (liii pi code config)
    (liii pi ai models)
    (liii pi ai thinking)
    (liii pi ai config model-metadata)
    (liii pi code core session-manager)
    (liii pi code core compaction session)
    (liii pi code core session-projection)
  ) ;import
  (export pi-load-session-state pi-resolve-session-state pi-session-state-of)
  (begin

    (define (%non-empty-string? v)
      (and (string? v) (not (string-null? (string-trim-both v))))
    ) ;define
    (define (%state-ref alist key)
      (let* ((str-key (if (symbol? key) (symbol->string key) key))
             (sym-key (if (string? key) (string->symbol key) key))
             (pair (and (pair? alist) (or (assoc str-key alist) (assoc sym-key alist))))
            ) ;
        (and pair (cdr pair))
      ) ;let*
    ) ;define

    (define (%cfg-with-thinking-level cfg level)
      (pi-cfg-set cfg 'thinking-level level)
    ) ;define
    (define %projection-thinking-levels pi-thinking-levels)
    (define (%apply-state-model cfg provider model-id source intent)
      (let* ((config-dir (pi-cfg-config-dir cfg))
             (models-store (or (pi-cfg-ref cfg 'models-store) '()))
             (auth (pi-load-auth config-dir))
             (api-key (pi-resolve-provider-key provider auth '() config-dir))
             (intent-provider (and (pair? intent) (%state-ref intent 'provider)))
             (meta (pi-ensure-catalog-meta (pi-resolve-model-metadata provider model-id models-store)
                     provider
                     model-id
                     models-store
                   ) ;pi-ensure-catalog-meta
             ) ;meta
            ) ;
        (cond
         ((and (equal? (pi-cfg-ref cfg 'provider) "all-in-one")
            (equal? source "assistant")
            (not (equal? provider "all-in-one"))
            (or (not (pair? intent)) (equal? intent-provider "all-in-one"))
          ) ;and
          (values cfg '())
         ) ;
         ((equal? provider "all-in-one") (values cfg '()))
         ((not (%non-empty-string? api-key))
          (values cfg
            (list (string-append "Session state model skipped: no credentials for provider \""
                    provider
                    "\"; using \""
                    (pi-cfg-ref cfg 'provider)
                    "/"
                    (pi-cfg-ref cfg 'model-id)
                    "\""
                  ) ;string-append
            ) ;list
          ) ;values
         ) ;
         ((not (and (pi-provider-has-model? provider model-id models-store)
                 (pi-model-metadata-matched? meta)
               ) ;and
          ) ;not
          (values cfg
            (list (string-append "Session state model skipped: \""
                    provider
                    "/"
                    model-id
                    "\" is unavailable; using \""
                    (pi-cfg-ref cfg 'provider)
                    "/"
                    (pi-cfg-ref cfg 'model-id)
                    "\""
                  ) ;string-append
            ) ;list
          ) ;values
         ) ;
         (else
           (values
             (pi-cfg-merge cfg
               (list (cons 'provider provider)
                 (cons 'provider-api (pi-cfg-provider-api cfg provider model-id))
                 (cons 'headers
                   (pi-resolve-request-headers models-store provider model-id api-key)
                 ) ;cons
                 (cons 'model-id model-id)
                 (cons 'model-meta meta)
                 (cons 'api-key api-key)
                 (cons 'supports-thinking
                   (pi-model-supports-thinking? models-store provider model-id)
                 ) ;cons
                 (cons 'proxy-url (pi-cfg-provider-proxy cfg provider))
               ) ;list
             ) ;pi-cfg-merge
             '()
           ) ;values
         ) ;else
        ) ;cond
      ) ;let*
    ) ;define

    (define (%apply-state-thinking cfg state)
      (let ((level (%state-ref state 'thinkingLevel)))
        (cond ((not (%non-empty-string? level)) (values cfg '()))
              ((not (member level %projection-thinking-levels))
               (values (%cfg-explicit-thinking cfg "off")
                 (list (string-append "Session state thinking level \""
                         level
                         "\" is not recognized; using \"off\""
                       ) ;string-append
                 ) ;list
               ) ;values
              ) ;
              (else
                (let* ((provider (pi-cfg-ref cfg 'provider))
                       (model-id (pi-cfg-ref cfg 'model-id))
                       (models-store (or (pi-cfg-ref cfg 'models-store) '()))
                       (available (pi-model-available-thinking-levels models-store provider model-id))
                       (clamped (and (pair? available) (pi-clamp-thinking-level level available)))
                      ) ;
                  (if (equal? clamped level)
                    (values (%cfg-explicit-thinking cfg level) '())
                    (values (%cfg-explicit-thinking cfg clamped)
                      (list (string-append "Session state thinking level \""
                              level
                              "\" is not supported by \""
                              provider
                              "/"
                              model-id
                              "\"; using "
                              (or clamped "no thinking parameter")
                            ) ;string-append
                      ) ;list
                    ) ;values
                  ) ;if
                ) ;let*
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (%cfg-explicit-thinking cfg level)
      (pi-cfg-set (%cfg-with-thinking-level cfg level) 'thinking-level-explicit? #t)
    ) ;define

    (define (pi-resolve-session-state cfg state parsed)
      (if (not (pair? state))
        (values cfg '())
        (let* ((cli-provider? (%non-empty-string? (pi-args-ref parsed 'provider)))
               (cli-model? (%non-empty-string? (pi-args-ref parsed 'model)))
               (state-model (%state-ref state 'model))
               (state-provider (%state-ref state-model 'provider))
               (state-model-id (or (%state-ref state-model 'modelId) (%state-ref state-model 'model-id))
               ) ;state-model-id
               (state-source (%state-ref state 'modelSource))
               (state-intent (%state-ref state 'modelIntent))
               (apply-model? (and (not cli-provider?)
                               (not cli-model?)
                               (or (%non-empty-string? state-provider) (%non-empty-string? state-model-id))
                             ) ;and
               ) ;apply-model?
              ) ;
          (let*-values (((cfg model-warnings)
                         (if apply-model?
                           (%apply-state-model cfg
                             (if (%non-empty-string? state-provider)
                               state-provider
                               (pi-cfg-ref cfg 'provider)
                             ) ;if
                             (if (%non-empty-string? state-model-id)
                               state-model-id
                               (pi-cfg-ref cfg 'model-id)
                             ) ;if
                             state-source
                             state-intent
                           ) ;%apply-state-model
                           (values cfg '())
                         ) ;if
                        ) ;
                        ((cfg thinking-warnings)
                         (if (%non-empty-string? (pi-args-ref parsed 'thinking-level))
                           (values cfg '())
                           (%apply-state-thinking cfg state)
                         ) ;if
                        ) ;
                       ) ;
            (values cfg (append model-warnings thinking-warnings))
          ) ;let*-values
        ) ;let*
      ) ;if
    ) ;define

    (define (pi-load-session-state parsed cfg)
      (if (pi-args-ref parsed 'no-session)
        #f
        (let* ((cwd (path->string (path-cwd)))
               (sdir (resolve-session-dir parsed cfg cwd))
               (sfile (resolve-resume-session-file parsed sdir))
              ) ;
          (if sfile
            (let-values (((msgs state diagnostics)
                          (pi-build-session-projection (pi-read-session-entries sfile))
                         ) ;
                        ) ;
              state
            ) ;let-values
            #f
          ) ;if
        ) ;let*
      ) ;if
    ) ;define

    (define (pi-session-state-of sfile)
      (if (and sfile (file-exists? sfile))
        (catch #t
          (lambda ()
            (let-values (((msgs state diagnostics)
                          (pi-build-session-projection (pi-read-session-entries sfile))
                         ) ;
                        ) ;
              state
            ) ;let-values
          ) ;lambda
          (lambda (tag . args) #f)
        ) ;catch
        #f
      ) ;if
    ) ;define
  ) ;begin
) ;define-library
