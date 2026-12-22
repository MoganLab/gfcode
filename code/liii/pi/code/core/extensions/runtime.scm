(define-library (liii pi code core extensions runtime)
  (export bind-extension-runtime)
  (import (scheme base)
    (only (srfi srfi-1) delete-duplicates)
    (liii list)
    (liii path)
    (liii pi ai config runtime)
    (liii pi ai message)
    (liii pi code config request-model)
    (liii pi code core extensions)
    (liii pi code core extension-notify)
    (liii pi code core session-entry)
    (liii pi code core session-projection)
    (liii pi code core compaction session)
    (liii pi code core session-manager append)
  ) ;import
  (begin
    ;; The worker retains the bound config between jobs, never in the global registry.

    ;; 已绑定 ctx 里的 add-dirs（缺失视为 '()）。幂等判定必须把它算进去：
    ;; 否则先以缺省 '() 绑定过的调用方（如 TUI worker 预绑定）会让后续带
    ;; add-dirs 的重绑静默失效，扩展永远看不到额外工作区。
    (define (bound-add-dirs cfg)
      (let ((ctx (pi-cfg-ref cfg 'extension-context)))
        (if (extension-context? ctx)
          (let ((entry (assq 'add-dirs (extension-context-extra ctx))))
            (if entry (cdr entry) '())
          ) ;let
          '()
        ) ;if
      ) ;let
    ) ;define

    (define* (bind-extension-runtime cfg file (add-dirs '()))
      (if (and (pi-cfg-ref cfg 'extension-context)
            (equal? file (pi-cfg-ref cfg 'extension-file))
            (equal? add-dirs (bound-add-dirs cfg))
          ) ;and
        cfg
        (%bind cfg file add-dirs)
      ) ;if
    ) ;define*

    (define* (%bind cfg file (add-dirs '()))
      (let* ((original (pi-cfg-ref cfg 'tools '()))
             (active original)
             (model-override #f)
             (leaf (pi-cfg-ref cfg 'active-leaf))
             (pending '())
             (delivered '())
             (busy? #f)
             (ending? #f)
             (scheduled? #f)
             ;; 写入闸门：flow 在提前触发扩展 agent_end（abort 路径）期间安装，
             ;; 保证扩展条目不会插到尚未落盘的本回合消息之前
             (before-write #f)
             (trigger (pi-cfg-ref cfg 'trigger-extension-turn))
             (reg (or (pi-cfg-ref cfg 'registry)
                    (current-extension-registry)
                    (default-extension-registry)
                  ) ;or
             ) ;reg
             (ui (pi-cfg-ref cfg 'extension-ui '()))
             (notify (or (assq 'notify ui)
                       (and (pi-extension-notify?) (cons 'notify pi-extension-notify))
                     ) ;or
             ) ;notify
            ) ;
        (define (get-tools)
          (append active '())
        ) ;define
        (define (set-tools names)
          (and (list? names)
            (every (lambda (n) (member n original)) names)
            (begin
              (set! active (delete-duplicates names))
              (get-tools)
            ) ;begin
          ) ;and
        ) ;define
        (define (entries)
          (if file
            (let-values (((path reason) (pi-session-path (pi-read-session-entries file) leaf)))
              (remove
                (lambda (e) (equal? (cdr (assoc "type" e)) "session"))
                path
              ) ;remove
            ) ;let-values
            '()
          ) ;if
        ) ;define
        (define (append-entry build)
          ;; 先让闸门把该落盘的回合消息补齐，再追加本条目，
          ;; 否则父链会绕过未落盘的消息，恢复回放顺序与内存消息顺序不一致
          (when (procedure? before-write)
            (before-write)
          ) ;when
          (let* ((path (and file (not leaf) (entries)))
                 (parent
                   (or leaf (and (pair? path) (cdr (assoc "id" (car (reverse path))))))
                 ) ;parent
                 (id (append-session-entry-at-leaf! file parent build))
                ) ;
            (when id
              (set! leaf id)
            ) ;when
            id
          ) ;let*
        ) ;define
        (define (write-message-entry build)
          (define (entry id parent ts)
            (let* ((e (build id parent ts))
                   (msg (and (pi-session-message-entry? e) (pi-session-message-entry-message e)))
                  ) ;
              (if (and model-override (pi-assistant-message? msg))
                (pi-session-message-entry id parent ts msg #t)
                e
              ) ;if
            ) ;let*
          ) ;define
          (append-entry entry)
        ) ;define
        (define (append-state type data)
          (append-entry (lambda (id parent ts) (pi-session-custom-entry id parent ts type data))
          ) ;append-entry
        ) ;define
        (define (enqueue build text mode trigger?)
          (unless (memq mode '(follow-up next-turn))
            (error 'value-error "unknown delivery mode" mode)
          ) ;unless
          (let ((id (append-entry build)) (msg (pi-user-message text)))
            (set! pending (append pending (list (list mode id msg))))
            (when (and (eq? mode 'follow-up) trigger? (not busy?) (not scheduled?))
              (set! scheduled? (or ending? (and trigger (trigger))))
            ) ;when
            id
          ) ;let
        ) ;define
        (define (send type text display mode trigger?)
          (enqueue (lambda (id parent ts)
                     (pi-session-custom-message-entry id parent ts type text display)
                   ) ;lambda
            text
            mode
            trigger?
          ) ;enqueue
        ) ;define
        (define (send-user text mode trigger?)
          (enqueue (lambda (id parent ts)
                     (pi-session-message-entry id parent ts (pi-user-message text))
                   ) ;lambda
            text
            mode
            trigger?
          ) ;enqueue
        ) ;define
        (define (notify-delivered messages)
          (let ((notify (pi-cfg-ref cfg 'extension-user-delivered #f)))
            (when (and (procedure? notify) (pair? messages))
              (for-each
                (lambda (m)
                  (let ((text (pi-user-message-content m)))
                    (when (string? text)
                      (notify text)
                    ) ;when
                  ) ;let
                ) ;lambda
                messages
              ) ;for-each
            ) ;when
          ) ;let
        ) ;define
        (define (take user-prompt?)
          (define (ready? entry)
            (or user-prompt? (eq? 'follow-up (car entry)))
          ) ;define
          (let ((messages (map caddr (filter ready? pending))))
            (set! pending (remove ready? pending))
            (set! delivered (append messages delivered))
            (notify-delivered messages)
            messages
          ) ;let
        ) ;define
        (define (take-follow)
          (take #f)
        ) ;define
        (define* (take-initial (user-prompt? #t))
          (set! delivered '())
          (set! scheduled? #f)
          (take user-prompt?)
        ) ;define*
        (define (call-ui key . args)
          (let ((p (if (eq? key 'notify) notify (assq key ui))))
            (and p (apply (cdr p) args))
          ) ;let
        ) ;define
        (define (request-model)
          (let* ((prepare (pi-cfg-ref cfg 'prepare-request))
                 (base (if (procedure? prepare) (prepare cfg) cfg))
                 (provider (pi-cfg-ref base 'provider))
                 (id (pi-cfg-ref base 'model-id))
                ) ;
            (and (string? provider)
              (positive? (string-length provider))
              (string? id)
              (positive? (string-length id))
              (cons provider id)
            ) ;and
          ) ;let*
        ) ;define
        (define (set-model! model)
          (unless (equal? model-override model)
            (set! model-override model)
            (call-ui 'model-override (and model (car model)) (and model (cdr model)))
          ) ;unless
        ) ;define
        (define (set-chain! id)
          (set-model! (and id (cons "all-in-one" id)))
        ) ;define
        (define* (apply-request-model base (parsed #f))
          (cond ((not model-override) base)
                ((equal? (car model-override) "all-in-one")
                 (pi-cfg-merge base
                   (list '(provider . "all-in-one")
                     '(provider-api . "all-in-one")
                     (cons 'model-id (cdr model-override))
                     '(model-meta . #f)
                     '(supports-thinking . #t)
                     '(api-key . #f)
                     '(headers)
                     '(proxy-url . #f)
                   ) ;list
                 ) ;pi-cfg-merge
                ) ;
                ((and (equal? (pi-cfg-ref base 'provider) (car model-override))
                   (equal? (pi-cfg-ref base 'model-id) (cdr model-override))
                 ) ;and
                 base
                ) ;
                (else (pi-derive-request-model base (car model-override) (cdr model-override) parsed)
                ) ;else
          ) ;cond
        ) ;define*
        (let* ((extra
                 (list (cons 'get-active-tools get-tools)
                   (cons 'config-dir (or (pi-cfg-ref cfg 'config-dir) (pi-cfg-ref cfg 'agent-dir)))
                   (cons 'set-request-chain! set-chain!)
                   (cons 'set-request-model! set-model!)
                   (cons 'get-request-model request-model)
                   (cons 'set-active-tools! set-tools)
                   (cons 'branch-entries entries)
                   (cons 'append-state! append-state)
                   (cons 'send-message! send)
                   (cons 'send-user-message! send-user)
                   (cons 'ui call-ui)
                   (cons 'add-dirs add-dirs)
                   (cons 'plan-control-chan (pi-cfg-ref cfg 'plan-control-chan #f))
                 ) ;list
               ) ;extra
               (ctx
                 (make-extension-context
                   :session-id
                   (and file (if (string? file) file (path->string file)))
                   :cwd      (path->string (path-cwd))
                   :model    (pi-cfg-ref cfg 'model-id)
                   :registry reg
                   :extra    extra
                   :notify   (and notify (cdr notify))
                   :has-ui   (or (pair? ui) (and notify #t))
                 ) ;make-extension-context
               ) ;ctx
               (emit
                 (lambda (name payload)
                   (when (eq? name 'agent_start)
                     (set! busy? #t)
                   ) ;when
                   (set! ending? (eq? name 'agent_end))
                   (when ending?
                     (set! busy? #f)
                   ) ;when
                   (let ((result (pi-emit! ctx name payload)))
                     (set! ending? #f)
                     result
                   ) ;let
                 ) ;lambda
               ) ;emit
              ) ;
          (pi-emit! ctx
            'session_start
            (list (cons 'session-id (extension-context-session-id ctx)))
          ) ;pi-emit!
          (pi-cfg-merge cfg
            (list (cons 'extension-context ctx)
              (cons 'extension-file file)
              (cons 'extension-apply-chain apply-request-model)
              (cons 'emit-extension-event emit)
              (cons 'get-active-tools get-tools)
              (cons 'take-extension-initial take-initial)
              (cons 'take-extension-follow take-follow)
              (cons 'extension-trigger-pending? (lambda () scheduled?))
              (cons 'extension-trigger-set! (lambda (fn) (set! trigger fn)))
              (cons 'extension-saved? (lambda (msg) (memq msg delivered)))
              (cons 'extension-pending-ids (lambda () (map cadr pending)))
              (cons 'extension-write write-message-entry)
              (cons 'extension-before-write-set! (lambda (fn) (set! before-write fn)))
              (cons 'extension-leaf (lambda () leaf))
            ) ;list
          ) ;pi-cfg-merge
        ) ;let*
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
