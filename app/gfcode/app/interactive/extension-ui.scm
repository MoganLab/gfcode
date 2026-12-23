(define-library (gfcode app interactive extension-ui)
  (export make-extension-ui handle-extension-ui! handle-extension-custom!
    register-extension-component-factory! extension-component->component
    dismiss-extension-custom! dismiss-extension-ui-requests!
  ) ;export
  (import (scheme base)
    (liii go)
    (liii uuid)
    (liii list)
    (liii string)
    (liii tui)
    (liii tui component)
    (liii unicode)
    (only (liii tui text-width) wrap-text)
    (liii pi code core extensions render)
    (gfcode view preview)
    (gfcode app interactive views theme)
    (gfcode app interactive footer)
    (gfcode app interactive app-view)
    (gfcode app interactive app-todos)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui-state)
    (gfcode app interactive extension-ui-queue)
    (gfcode app interactive review-control)
    (gfcode app interactive plan-control)
  ) ;import
  (begin
    (define %mode-hint-sep " · ")

    (define (%dim-mode-status text)
      (let ((idx (string-position %mode-hint-sep text)))
        (if (not idx)
          text
          (string-append (substring text 0 idx)
            %fg-dim
            (substring text idx (string-length text))
            %ansi-reset
          ) ;string-append
        ) ;if
      ) ;let
    ) ;define

    (define (%await-ui-reply! answers timeout-ms)
      (let ((tag (list 'ui-wait-token)))
        (let ((v (catch #t (lambda () (chan-recv! answers timeout-ms tag)) (lambda args tag)))
             ) ;
          (if (or (eq? v tag) (eof-object? v)) #f v)
        ) ;let
      ) ;let
    ) ;define

    (define* (make-extension-ui events answers (custom-timeout-ms 300000))
      (define (dispatch key wait?)
        (lambda args
          (if wait?
            (let ((reply (make-chan 1)))
              (and
                (chan-send! events
                  (cons 'extension_ui (cons key (append args (list reply))))
                  2000
                ) ;chan-send!
                (%await-ui-reply! reply custom-timeout-ms)
              ) ;and
            ) ;let
            (chan-send! events (cons 'extension_ui (cons key args)) 2000)
          ) ;if
        ) ;lambda
      ) ;define
      ;; widget 适配器透传可选 options：旧调用继续发送 (title value)，
      ;; 新调用追加 ((placement . aboveEditor)) 形成 (title value options)，
      ;; 事件仍为 (extension_ui widget title value options)。
      (define (widget-dispatch title value . options)
        (and
          (chan-send! events
            (cons 'extension_ui (cons 'widget (cons title (cons value options))))
            2000
          ) ;chan-send!
          #t
        ) ;and
      ) ;define
      ;; 通用 custom UI 请求：只跨通道携带请求 ID、工厂名与可序列化参数，
      ;; 事件为 (extension_custom id factory-name args)，回传原始答案值或 #f。
      ;; 记录实例不跨 go 会话传递（不同会话的类型标记不保证相等）。
      (define (custom-dispatch factory-name args)
        (let ((id (uuid4)) (reply (make-chan 1)))
          (and (chan-send! events (list 'extension_custom id factory-name args reply) 2000)
            (%await-ui-reply! reply custom-timeout-ms)
          ) ;and
        ) ;let
      ) ;define
      (list (cons 'select (dispatch 'select #t))
        (cons 'editor (dispatch 'editor #t))
        (cons 'preview (dispatch 'preview #t))
        (cons 'model-override (dispatch 'model-override #f))
        (cons 'status (dispatch 'status #f))
        (cons 'widget widget-dispatch)
        (cons 'custom custom-dispatch)
      ) ;list
    ) ;define*

    (define (choice-lines title options index width)
      (let* ((w (max 1 width))
             (border (string-append %fg-border (utf8-make-string w #\─) %ansi-reset))
             (start
               (max 0 (min (- index 5) (- (length options) 10)))
             ) ;start
             (visible (min 10 (length options)))
            ) ;
        (define (styled color text)
          (map (lambda (part) (string-append color part %ansi-reset)) (wrap-text text w))
        ) ;define
        (define (row option i)
          (if (= i index)
            (styled %fg-accent (string-append " → " option))
            (styled %fg-user (string-append "   " option))
          ) ;if
        ) ;define
        (append (list border "")
          (styled (string-append %fg-accent "\x1b;[1m") (string-append " " title))
          '("")
          (apply append
            (map row (take (drop options start) visible) (iota visible start))
          ) ;apply
          (if (> (length options) visible)
            (styled %fg-dim (format #f "  (~D/~D)" (+ index 1) (length options)))
            '()
          ) ;if
          '("")
          (styled %fg-output " ↑↓ navigate  Enter select  Esc cancel")
          (list "" border)
        ) ;append
      ) ;let*
    ) ;define

    (define (move-index key index size)
      (case key
       ((up) (max 0 (- index 1)))
       ((down) (max 0 (min (- size 1) (+ index 1))))
       (else index)
      ) ;case
    ) ;define

    (define (make-selector key title value finish)
      (let ((index 0)
            (ed (and (not (eq? key 'select)) (make-text-input value :multiline #t :focused #t))
            ) ;ed
           ) ;
        (define (render comp width)
          (if ed
            (cons title (component-render ed width))
            (choice-lines title value index width)
          ) ;if
        ) ;define
        (define (input comp k)
          (case k
           ((escape ctrl-c) (finish #f))
           ((enter)
            (finish (if ed (editor-text ed) (and (pair? value) (list-ref value index))))
           ) ;
           ((tab) #t)
           (else
             (if ed
               (component-handle-input ed k)
               (set! index (move-index k index (length value)))
             ) ;if
             #t
           ) ;else
          ) ;case
        ) ;define
        (make-component :render render :handle-input input)
      ) ;let
    ) ;define

    (define (install-selector! app key title value answers)
      (let ((done? #f))
        (define (finish result)
          (unless done?
            (set! done? #t)
            (%pi-app-active-selector-set! app #f)
            (chan-send! answers result 1000)
            (pi-app-restore-view! app)
            (extension-ui-queue-drain! app)
          ) ;unless
          #t
        ) ;define
        (let ((comp
                (catch #t
                  (lambda ()
                    (if (eq? key 'preview)
                      (make-markdown-preview (pi-app-term app)
                        title
                        value
                        finish
                        :height (if (equal? title "plan.md") 'auto 'half)
                        :cancellable?
                        (not (or (equal? title "plan.md")
                               (and (string? title) (string-contains? title "Code Review"))
                             ) ;or
                        ) ;not
                      ) ;make-markdown-preview
                      (make-selector key title value finish)
                    ) ;if
                  ) ;lambda
                  (lambda (tag . args) #f)
                ) ;catch
              ) ;comp
             ) ;
          (if comp
            (begin
              (component-data-set! comp
                (cons (cons 'extension-ui-request finish)
                  (if (list? (component-data comp)) (component-data comp) '())
                ) ;cons
              ) ;component-data-set!
              (%pi-app-active-selector-set! app comp)
            ) ;begin
            (begin
              (%pi-app-active-selector-set! app #f)
              (finish #f)
            ) ;begin
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (handle-extension-ui! app key title value . rest)
      (let* ((state (%pi-app-extension-ui app))
             (answers
               (if (and (pair? rest) (chan? (car rest)))
                 (car rest)
                 (extension-ui-state-answers state)
               ) ;if
             ) ;answers
             ;; widget 请求可携带可选 options alist，其余请求忽略它
             (options
               (if
                 (and (pair? rest) (not (chan? (car rest))) (pair? (car rest)))
                 (car rest)
                 '()
               ) ;if
             ) ;options
            ) ;
        (cond
         ((eq? key 'model-override)
          (let* ((model
                   (and value
                     (find
                       (lambda (m) (and (member (cons 'provider title) m) (member (cons 'id value) m)))
                       (pi-app-models app)
                     ) ;find
                   ) ;and
                 ) ;model
                 (reasoning (and model (assq 'reasoning model)))
                ) ;
            (pi-footer-set-model-override! (%pi-app-footer app)
              title
              value
              (if reasoning (cdr reasoning) (pi-app-supports-thinking? app))
            ) ;pi-footer-set-model-override!
          ) ;let*
         ) ;
         ((and (eq? key 'widget) (equal? title "plan-mode-preview"))
          (%pi-app-plan-snapshot-set! app value)
         ) ;
         ((and (eq? key 'widget) (equal? title %todos-snapshot-widget-title))
          (pi-app-sync-todos-snapshot! app value)
         ) ;
         ((and (eq? key 'status) (equal? title "review-mode"))
          (pi-app-review-sync-from-backend! app value)
         ) ;
         ((and (eq? key 'status) (equal? title "plan-mode"))
          (pi-app-plan-sync-from-backend! app value)
         ) ;
         ((memq key '(status widget))
          (let ((v (if (and (eq? key 'status) (equal? title "review-mode") (string? value))
                     (%dim-mode-status value)
                     value
                   ) ;if
                ) ;v
               ) ;
            (extension-ui-state-set! state key title v options)
          ) ;let
         ) ;
         ((pi-app-active-selector app)
          (extension-ui-queue-install! app
            (lambda () (install-selector! app key title value answers))
            answers
          ) ;extension-ui-queue-install!
         ) ;
         (else
           (let ((ok (catch #t
                       (lambda () (install-selector! app key title value answers) #t)
                       (lambda (tag . args) #f)
                     ) ;catch
                 ) ;ok
                ) ;
             (unless ok
               (chan-send! answers #f 1000)
             ) ;unless
           ) ;let
         ) ;else
        ) ;cond
      ) ;let*
    ) ;define

    ;; 组件工厂注册表：前台会话启动时注册，按工厂名解析构造过程。
    ;; make 过程接收 (args reply)，reply 回传答案值或 #f，返回 <extension-component>。
    (define %extension-component-factories '())

    (define (register-extension-component-factory! factory)
      (let ((name (extension-component-factory-name factory))
            (mk (extension-component-factory-make factory))
           ) ;
        (set! %extension-component-factories
          (cons (cons name (cons mk factory))
            (remove (lambda (p) (equal? name (car p))) %extension-component-factories)
          ) ;cons
        ) ;set!
      ) ;let
    ) ;define

    (define (%lookup-extension-component-factory name)
      (let ((pair (assoc name %extension-component-factories)))
        (and pair (cadr pair))
      ) ;let
    ) ;define

    ;; 将 <extension-component> 适配为 (liii tui component) 组件：render/handle-input
    ;; 委托给记录字段；component-data 携带 (extension-custom cursor-position)。
    (define (extension-component->component extcomp done)
      (let* ((render-proc (extension-component-render extcomp))
             (handle-input-proc (extension-component-handle-input extcomp))
             (cp-proc (extension-component-cursor-position extcomp))
            ) ;
        (define (render comp w)
          (render-proc w)
        ) ;define
        (define (input comp key)
          (when (procedure? handle-input-proc)
            (handle-input-proc key)
          ) ;when
          #t
        ) ;define
        (define (invalidate comp)
          (let ((inv (extension-component-invalidate extcomp)))
            (and (procedure? inv) (inv))
          ) ;let
        ) ;define
        (let ((comp (make-component :render render :handle-input input :invalidate invalidate)
              ) ;comp
             ) ;
          (component-data-set! comp (list 'extension-custom cp-proc done))
          comp
        ) ;let
      ) ;let*
    ) ;define

    ;; 处理通用 custom UI 请求：解析工厂，构造组件并挂载为活动选择器，
    ;; 用户完成后经 answers 回传原始答案向量或 #f。
    (define (handle-extension-custom! app id factory-name args . rest)
      (let* ((answers
               (if (and (pair? rest) (chan? (car rest)))
                 (car rest)
                 (extension-ui-state-answers (%pi-app-extension-ui app))
               ) ;if
             ) ;answers
             (mk (%lookup-extension-component-factory factory-name))
            ) ;
        (cond ((not mk) (chan-send! answers #f 1000))
              ((pi-app-active-selector app)
               (extension-ui-queue-install! app
                 (lambda () (%install-extension-custom! app mk args answers))
                 answers
               ) ;extension-ui-queue-install!
              ) ;
              (else (pi-app-selection-clear! app)
                (%install-extension-custom! app mk args answers)
              ) ;else
        ) ;cond
      ) ;let*
    ) ;define
    (define (%install-extension-custom! app mk args answers)
      (define (done value)
        (pi-app-selection-clear! app)
        (%pi-app-active-selector-set! app #f)
        (chan-send! answers value 1000)
        ;; 后台对话框完成后，若 /view 阅读器被挂起则恢复
        (pi-app-restore-view! app)
        (extension-ui-queue-drain! app)
        #t
      ) ;define
      (let ((result
              (catch #t
                (lambda ()
                  (let ((extcomp (mk args done)))
                    (if (extension-component? extcomp)
                      (list 'ok (extension-component->component extcomp done))
                      (list 'invalid extcomp)
                    ) ;if
                  ) ;let
                ) ;lambda
                (lambda (tag . err-args) (list 'error tag err-args))
              ) ;catch
            ) ;result
           ) ;
        (cond ((eq? (car result) 'ok) (%pi-app-active-selector-set! app (cadr result)))
              ((eq? (car result) 'error)
               (pi-app-flash! app
                 (string-append "Extension custom UI factory error: "
                   (object->string (cdr result))
                 ) ;string-append
                 5000
               ) ;pi-app-flash!
               (done #f)
              ) ;
              (else (pi-app-flash! app "Extension custom UI factory failed" 5000) (done #f))
        ) ;cond
      ) ;let
    ) ;define

    (define (dismiss-extension-ui-requests! app)
      (let ((sel (pi-app-active-selector app)))
        (extension-ui-queue-dismiss! app)
        (when (and (component? sel) (pair? (component-data sel)))
          (let ((entry (assq 'extension-ui-request (component-data sel))))
            (when (pair? entry)
              ((cdr entry) #f)
            ) ;when
          ) ;let
        ) ;when
        #t
      ) ;let
    ) ;define

    ;; 退出清理：若活动选择器是扩展自定义组件，触发其 done 回调结算 #f，
    ;; 避免遗留挂起的后台请求。返回是否触发了结算。
    (define (dismiss-extension-custom! app)
      (let* ((sel (pi-app-active-selector app)) (d (and sel (component-data sel))))
        (if (and (pair? d) (eq? (car d) 'extension-custom))
          (begin
           ((caddr d) #f)
           #t
          ) ;begin
          #f
        ) ;if
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
