(define-library (liii pi code core extensions runtime)
  (export bind-extension-runtime)
  (import (scheme base)
    (only (srfi srfi-1) delete-duplicates)
    (liii list)
    (liii path)
    (liii json)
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
             (leaf-verified? #f)
             (verified-leaf-id #f)
             (verified-leaf-row #f)
             (pending '())
             (delivered '())
             (busy? #f)
             (ending? #f)
             (scheduled? #f)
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
        (define (session-file-lines p-str offset)
          (catch #t (lambda () (path-read-lines p-str #f offset 1)) (lambda args #f))
        ) ;define
        (define (line-id-at p-str row)
          (let ((lines (session-file-lines p-str row)))
            (and (pair? lines)
              (let ((obj (catch #t (lambda () (string->json (car lines))) (lambda _ #f))))
                (and (json-object? obj)
                  (not (equal? (json-ref-string obj "type" "") "session"))
                  (json-ref-string obj "id" "")
                ) ;and
              ) ;let
            ) ;and
          ) ;let
        ) ;define
        (define (verified-leaf-present?)
          (and file
            (integer? verified-leaf-row)
            (>= verified-leaf-row 0)
            (string? verified-leaf-id)
            (let ((p-str (if (string? file) file (path->string file))))
              (and (file-exists? p-str)
                ;; 已校验叶必须仍是文件末行：其后出现任何记录都视为
                ;; 外部写入导致的缓存失效，回退全量校验，避免在已被
                ;; 正确终止的外部记录后再补换行而拼出空行。
                (null? (session-file-lines p-str (+ verified-leaf-row 1)))
                (equal? (line-id-at p-str verified-leaf-row) verified-leaf-id)
              ) ;and
            ) ;let
          ) ;and
        ) ;define
        (define (cached-leaf-valid?)
          (and leaf-verified?
            (string? leaf)
            (string? verified-leaf-id)
            (equal? leaf verified-leaf-id)
            (verified-leaf-present?)
          ) ;and
        ) ;define
        (define (session-entry-count)
          (and file
            (let ((p-str (if (string? file) file (path->string file))))
              (and (file-exists? p-str)
                (catch #t (lambda () (length (path-read-lines p-str))) (lambda args #f))
              ) ;and
            ) ;let
          ) ;and
        ) ;define
        (define (append-entry build)
          (when (procedure? before-write)
            (before-write)
          ) ;when
          (let* ((cached-valid? (cached-leaf-valid?))
                 (branch (and file (not cached-valid?) (not leaf) (entries)))
                 (parent
                   (or leaf (and (pair? branch) (cdr (assoc "id" (car (reverse branch))))))
                 ) ;parent
                 (before-count #f)
                 (row-receiver (lambda (count) (set! before-count count)))
                 (id (append-session-entry-at-leaf! file parent build
                       cached-valid? row-receiver verified-leaf-row
                     ) ;append-session-entry-at-leaf!
                 ) ;id
                ) ;
            (when id
              (set! leaf id)
              (set! leaf-verified? #t)
              (set! verified-leaf-id (string-copy id))
              (set! verified-leaf-row
                (if (and cached-valid? (integer? verified-leaf-row))
                  (+ verified-leaf-row 1)
                  (if (and (integer? before-count) (>= before-count 0))
                    before-count
                    (let ((count (session-entry-count)))
                      (if (and (integer? count) (> count 0)) (- count 1) 0)
                    ) ;let
                  ) ;if
                ) ;if
              ) ;set!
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
        (define (take user-prompt?)
          (define (ready? entry)
            (or user-prompt? (eq? 'follow-up (car entry)))
          ) ;define
          (let ((messages (map caddr (filter ready? pending))))
            (set! pending (remove ready? pending))
            (set! delivered (append messages delivered))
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
        (define (%first-n xs n)
          (if (or (<= n 0) (not (pair? xs)))
            '()
            (cons (car xs) (%first-n (cdr xs) (- n 1)))
          ) ;if
        ) ;define
        (define (call-ui key . args)
          (let ((p (if (eq? key 'notify) notify (assq key ui))))
            (and p
              (let ((cb (cdr p)) (n (length args)))
                (and (procedure? cb)
                  (let ((ar (catch #t (lambda () (arity cb)) (lambda a #f))))
                    (if (or (not (pair? ar)) (>= (cdr ar) n))
                      (apply cb args)
                      (apply cb (%first-n args (cdr ar)))
                    ) ;if
                  ) ;let
                ) ;and
              ) ;let
            ) ;and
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
                   (cons 'review-control-chan (pi-cfg-ref cfg 'review-control-chan #f))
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
