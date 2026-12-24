;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; Agent 主循环的 all-in-one 请求适配：伪模型 -> 健康节点 -> 真实协议。
(define-library (liii pi code all-in-one request)
  (import (scheme base)
    (liii list)
    (liii path)
    (liii string)
    (liii pi ai dispatch)
    (liii pi ai message)
    (liii pi ai config model-metadata)
    (liii pi ai thinking)
    (liii pi code cli args query)
    (liii pi code config)
    (liii pi code modes output)
    (liii pi code all-in-one alarm)
    (liii pi code all-in-one defaults)
    (liii pi code all-in-one loader)
    (liii pi code all-in-one probe)
    (liii pi code all-in-one provider)
    (liii pi code all-in-one recovery)
    (liii pi code all-in-one scheduler)
    (liii pi code all-in-one state)
    (liii pi code all-in-one thinking)
    (liii pi code all-in-one types)
  ) ;import
  (export pi-all-in-one-request-stream)
  (begin

    (define (%exhausted-message)
      (pi-assistant-message '()
        "error"
        "All nodes in the all-in-one chain failed probe"
      ) ;pi-assistant-message
    ) ;define

    (define (%node-request-keys)
      '(provider provider-api model-id api-key model-meta models-store headers
         thinking-level supports-thinking proxy-url config-dir
         thinking-level-explicit? oauth-store request-oauth-key
         refresh-oauth-key)
    ) ;define

    (define (%node-config config provider model-id thinking-level)
      (let* ((parsed (make-pi-cli-args
                       :provider       provider
                       :model          model-id
                       :thinking-level thinking-level
                       :no-tools       #t
                     ) ;make-pi-cli-args
             ) ;parsed
             (dir-str (path->string (pi-cfg-config-dir config)))
             (node-cfg (resolve-pi-config parsed (list (cons "PI_CODING_AGENT_DIR" dir-str)))
             ) ;node-cfg
             (keys (%node-request-keys))
             (pairs (map (lambda (key) (%node-config-pair key node-cfg thinking-level)) keys)
             ) ;pairs
            ) ;
        (pi-cfg-merge config pairs)
      ) ;let*
    ) ;define

    (define (%node-config-pair key node-cfg thinking-level)
      (cond ((eq? key 'thinking-level) (cons 'thinking-level thinking-level))
            ((eq? key 'thinking-level-explicit?) (cons key #f))
            (else (cons key (pi-cfg-ref node-cfg key)))
      ) ;cond
    ) ;define

    (define (%node-config-failure provider model-id tag args dir)
      (let* ((detail
               (if (pair? args)
                 (let ((d (car args)))
                   (if (string? d) d (object->string d))
                 ) ;let
                 (object->string tag)
               ) ;if
             ) ;detail
             (code 'config-error)
            ) ;
        (pi-alarm-log! "FAIL" provider model-id code detail dir)
        (pi-assistant-message '() :stop-reason "error" :error-message detail)
      ) ;let*
    ) ;define

    (define (%node-context-window node-config)
      (let ((meta (pi-cfg-ref node-config 'model-meta)))
        (cond ((pi-model-metadata? meta) (pi-model-metadata-context-window meta))
              ((pair? meta) (cdr (or (assoc 'context-window meta) '(#f . #f))))
              (else #f)
        ) ;cond
      ) ;let
    ) ;define

    (define (%emit-active-node cfg provider model-id thinking-level node-config)
      (let* ((emit (pi-cfg-ref cfg 'emit))
             (window (%node-context-window node-config))
             (supports? (pi-cfg-ref node-config 'supports-thinking #t))
            ) ;
        (when (procedure? emit)
          (emit 'active_node (list provider model-id thinking-level window supports?))
        ) ;when
      ) ;let*
    ) ;define

    (define (%request-failed? response)
      (and (pi-assistant-message? response)
        (equal? (pi-assistant-message-stop-reason response) "error")
      ) ;and
    ) ;define

    (define (%cfg-ref cfg key default-val)
      (pi-cfg-ref cfg key default-val)
    ) ;define

    (define (%node-effective-thinking-level config node-default-level provider model-id)
      (let* ((explicit? (%cfg-ref config 'thinking-level-explicit? #f))
             (explicit-tl (if explicit? (%cfg-ref config 'thinking-level #f) #f))
             (models-store (%cfg-ref config 'models-store #f))
            ) ;
        (resolve-node-thinking-level explicit-tl node-default-level models-store
          provider model-id
        ) ;resolve-node-thinking-level
      ) ;let*
    ) ;define

    (define (%execute-node config system-prompt tools on-event timeout
              request-fn chain-id last-exec-box
            ) ;%execute-node
      (lambda (provider model-id thinking-level messages)
        (let* ((eff-tl (%node-effective-thinking-level config thinking-level provider model-id)
               ) ;eff-tl
               (_ (when (vector? last-exec-box)
                    (vector-set! last-exec-box 0 (list provider model-id))
                  ) ;when
               ) ;_
               (explicit? (%cfg-ref config 'thinking-level-explicit? #f))
               (_ (when explicit?
                    (pi-log-thinking-clamp! config
                      chain-id
                      provider
                      model-id
                      (%cfg-ref config 'thinking-level #f)
                      eff-tl
                    ) ;pi-log-thinking-clamp!
                  ) ;when
               ) ;_
               (dir-str (path->string (pi-cfg-config-dir config)))
               (node-config (catch 'pi-config-error
                              (lambda () (%node-config config provider model-id eff-tl))
                              (lambda (tag . args) (%node-config-failure provider model-id tag args dir-str))
                            ) ;catch
               ) ;node-config
              ) ;
          (if (%request-failed? node-config)
            node-config
            (begin
              (%emit-active-node config provider model-id eff-tl node-config)
              (let ((request (or request-fn pi-request-provider-stream)))
                (request provider node-config messages system-prompt tools on-event timeout)
              ) ;let
            ) ;begin
          ) ;if
        ) ;let*
      ) ;lambda
    ) ;define

    (define (%find-node-index nodes provider model-id)
      (let loop
        ((rest nodes) (i 0))
        (cond ((null? rest) #f)
              ((and (equal? (chain-node-provider (car rest)) provider)
                 (equal? (chain-node-model (car rest)) model-id)
               ) ;and
               i
              ) ;
              (else (loop (cdr rest) (+ i 1)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%probe-config base-cfg)
      (let* ((raw-meta (pi-cfg-ref base-cfg 'model-meta #f))
             (probe-meta (pi-probe-max-tokens-metadata raw-meta))
            ) ;
        (pi-cfg-set base-cfg 'model-meta probe-meta)
      ) ;let*
    ) ;define

    (define (%probe-node cfg)
      (lambda (node timeout-ms dir request-fn)
        (let* ((dir-str (if (string? dir) dir (path->string dir)))
               (provider (chain-node-provider node))
               (model-id (chain-node-model node))
               (eff-tl (%node-effective-thinking-level cfg
                         (chain-node-thinking-level node)
                         provider
                         model-id
                       ) ;%node-effective-thinking-level
               ) ;eff-tl
              ) ;
          (pi-probe-node node
            timeout-ms
            dir-str
            (lambda (p node-cfg msgs sys-prompt tools probe-timeout retry)
              (pi-request-provider p
                (%probe-config (%node-config cfg p model-id eff-tl))
                msgs
                sys-prompt
                tools
                probe-timeout
                (if retry retry (pi-probe-retry-config (%cfg-ref cfg 'settings #f)))
              ) ;pi-request-provider
            ) ;lambda
          ) ;pi-probe-node
        ) ;let*
      ) ;lambda
    ) ;define

    (define (%run-chain-turn chain chain-id messages skip-idx execute aio-cfg
              dir probe-adapter config last-exec-box
            ) ;%run-chain-turn
      (let loop
        ((attempts 0) (skip skip-idx))
        (let ((result (pi-chain-execute chain
                        messages
                        execute
                        aio-cfg
                        dir
                        #f
                        probe-adapter
                        skip
                        (%cfg-ref config 'now-fn #f)
                      ) ;pi-chain-execute
              ) ;result
             ) ;
          (cond ((not (%request-failed? result)) result)
                ((< attempts (- (length (chain-def-nodes chain)) 1))
                 (let* ((last-exec (and (vector? last-exec-box) (vector-ref last-exec-box 0)))
                        (nodes (chain-def-nodes chain))
                        (exec-idx (and (pair? last-exec)
                                    (%find-node-index nodes (car last-exec) (cadr last-exec))
                                  ) ;and
                        ) ;exec-idx
                        (failed-index (or exec-idx
                                        (pi-chain-current-sticky-index chain-id)
                                        (and (integer? skip) skip)
                                        0
                                      ) ;or
                        ) ;failed-index
                       ) ;
                   (%record-and-skip chain chain-id failed-index)
                   (when (vector? last-exec-box)
                     (vector-set! last-exec-box 0 #f)
                   ) ;when
                   (loop (+ attempts 1) failed-index)
                 ) ;let*
                ) ;
                (else (pi-chain-settle-exhausted! chain dir))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    (define (%record-and-skip chain chain-id failed-index)
      (let* ((nodes (chain-def-nodes chain))
             (failed-node (and (integer? failed-index)
                            (>= failed-index 0)
                            (< failed-index (length nodes))
                            (list-ref nodes failed-index)
                          ) ;and
             ) ;failed-node
            ) ;
        (when failed-node
          (pi-chain-record-node-failure! failed-node)
        ) ;when
        (pi-chain-clear-sticky-node! chain-id)
      ) ;let*
    ) ;define

    (define (%recovery-options config chain-id dir)
      (let* ((poll-steering (%cfg-ref config 'get-steering-messages (lambda () '())))
             (emit (or (%cfg-ref config 'emit #f) (lambda args #f)))
             (base (list (cons 'chain-id chain-id)
                     (cons 'config-dir dir)
                     (cons 'poll-steering poll-steering)
                     (cons 'emit emit)
                   ) ;list
             ) ;base
            ) ;
        (fold
          (lambda (k acc)
            (let ((v (%cfg-ref config k #f)))
              (if v (cons (cons k v) acc) acc)
            ) ;let
          ) ;lambda
          base
          '(now-fn sleep-fn aborted? step-ms)
        ) ;fold
      ) ;let*
    ) ;define

    (define (%resolve-chain aio-cfg chain-id)
      (let* ((user-chains (if (all-in-one-cfg? aio-cfg) (all-in-one-cfg-chains aio-cfg) '()))
             (default-chains (all-in-one-default-chains))
             (all-chains (append user-chains default-chains))
            ) ;
        (and chain-id (find (lambda (c) (equal? (chain-def-id c) chain-id)) all-chains))
      ) ;let*
    ) ;define

    (define* (pi-all-in-one-request-stream provider
               config
               messages
               system-prompt
               tools
               on-event
               timeout
               (probe-fn #f)
               (request-fn #f)
             ) ;pi-all-in-one-request-stream
      (let* ((dir (pi-cfg-config-dir config))
             (aio-cfg (all-in-one-load-or-default-config dir))
             (raw-model-id (%cfg-ref config 'model-id #f))
             (chain (%resolve-chain aio-cfg raw-model-id))
            ) ;
        (cond ((not chain) (%exhausted-message))
              ((null? (chain-def-nodes chain))
               (pi-assistant-message '()
                 :stop-reason "error"
                 :error-message
                 (string-append "all-in-one/"
                   (chain-def-id chain)
                   " 未配置任何节点，请使用 /config 添加节点后重试。"
                 ) ;string-append
               ) ;pi-assistant-message
              ) ;
              (else
                (let* ((canonical-id (chain-def-id chain))
                       (last-exec-box (vector #f))
                       (execute (%execute-node config system-prompt tools
                                  on-event timeout request-fn canonical-id
                                  last-exec-box
                                ) ;%execute-node
                       ) ;execute
                       (probe-adapter (or probe-fn (%probe-node config)))
                       (run-turn (lambda (msgs skip)
                                   (%run-chain-turn chain canonical-id msgs skip
                                     execute aio-cfg dir probe-adapter config
                                     last-exec-box
                                   ) ;%run-chain-turn
                                 ) ;lambda
                       ) ;run-turn
                       (initial (run-turn messages #f))
                      ) ;
                  (if (not (eq? initial 'all-nodes-exhausted))
                    initial
                    (pi-recovery-run (lambda () (run-turn messages #f))
                      aio-cfg
                      (%recovery-options config canonical-id dir)
                    ) ;pi-recovery-run
                  ) ;if
                ) ;let*
              ) ;else
        ) ;cond
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
