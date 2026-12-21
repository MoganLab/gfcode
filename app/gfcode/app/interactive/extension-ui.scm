(define-library (gfcode app interactive extension-ui)
  (export make-extension-ui handle-extension-ui!)
  (import (scheme base)
    (liii go)
    (liii list)
    (liii string)
    (liii tui)
    (liii tui component)
    (liii unicode)
    (only (liii tui text-width) wrap-text)
    (gfcode view preview)
    (gfcode app interactive views theme)
    (gfcode app interactive footer)
    (gfcode app interactive app-view)
    (gfcode app interactive state)
  ) ;import
  (begin
    ;; plan-mode 状态栏：保留模式名称原色，仅弱化首个 “ · ” 起的操作提示，
    ;; 对齐下方上下文信息的 dim 配色；末尾复位。
    (define %plan-hint-sep " · ")

    (define (%dim-plan-mode-status text)
      (let ((idx (string-position %plan-hint-sep text)))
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

    (define* (make-extension-ui events answers (questionnaire-port #f))
      (define (dispatch key wait?)
        (lambda args
          (and (chan-send! events (cons 'extension_ui (cons key args)) 2000)
            (if wait? (chan-recv! answers) #t)
          ) ;and
        ) ;lambda
      ) ;define
      (let ((base (list (cons 'select (dispatch 'select #t))
                    (cons 'editor (dispatch 'editor #t))
                    (cons 'preview (dispatch 'preview #t))
                    (cons 'model-override (dispatch 'model-override #f))
                    (cons 'status (dispatch 'status #f))
                    (cons 'widget (dispatch 'widget #f))
                  ) ;list
            ) ;base
           ) ;
        (if questionnaire-port
          (append base (list (cons 'questionnaire (lambda (qs) (questionnaire-port qs)))))
          base
        ) ;if
      ) ;let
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
      (define (finish result)
        (%pi-app-active-selector-set! app #f)
        (chan-send! answers result 1000)
        ;; 后台选择/编辑完成后，若 /view 阅读器被挂起则恢复
        (pi-app-restore-view! app)
        #t
      ) ;define
      (%pi-app-active-selector-set! app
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
      ) ;%pi-app-active-selector-set!
    ) ;define

    (define (handle-extension-ui! app key title value)
      (let* ((state (%pi-app-extension-ui app)) (answers (vector-ref state 0)))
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
         ((memq key '(status widget))
          (let* ((id (cons key title))
                 (v (if (and (eq? key 'status) (equal? title "plan-mode") (string? value))
                      (%dim-plan-mode-status value)
                      value
                    ) ;if
                 ) ;v
                 (items
                   (remove (lambda (p) (equal? id (car p))) (vector-ref state 1))
                 ) ;items
                ) ;
            (vector-set! state 1 (if v (append items (list (cons id v))) items))
          ) ;let*
         ) ;
         ((pi-app-active-selector app)
          (cond ((pi-app-view-active? app)
                 ;; /view 阅读器激活时，暂存阅读器再展示选择/编辑器
                 (pi-app-suspend-view! app)
                 (install-selector! app key title value answers)
                ) ;
                (else (chan-send! answers #f 1000))
          ) ;cond
         ) ;
         (else (install-selector! app key title value answers))
        ) ;cond
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
