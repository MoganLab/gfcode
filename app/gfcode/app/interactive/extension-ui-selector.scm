(define-library (gfcode app interactive extension-ui-selector)
  (export extension-ui-install-selector!
    extension-ui-escape-disabled?
    extension-ui-escape-no-abort?
  ) ;export
  (import (scheme base)
    (liii string)
    (liii list)
    (liii tui)
    (liii tui component)
    (liii unicode)
    (only (liii tui text-width) wrap-text)
    (gfcode view preview)
    (gfcode app interactive views theme)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui-queue)
  ) ;import
  (begin
    (define (choice-lines title options index width escape-hint)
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
          (styled %fg-output
            (if escape-hint
              (string-append " ↑↓ navigate  Enter select  " escape-hint)
              " ↑↓ navigate  Enter select"
            ) ;if
          ) ;styled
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

    (define (make-selector key title value finish escape-enabled? escape-hint)
      (let ((index 0)
            (ed (and (not (eq? key 'select)) (make-text-input value :multiline #t :focused #t))
            ) ;ed
           ) ;
        (define (render comp width)
          (if ed
            (cons title (component-render ed width))
            (choice-lines title value index width escape-hint)
          ) ;if
        ) ;define
        (define (input comp k)
          (case k
           ((escape) (if escape-enabled? (finish #f) #t))
           ((ctrl-c) (finish #f))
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

    (define (%escape-hint-value hint-entry)
      (let ((raw (and hint-entry (cdr hint-entry))))
        (cond
         ((and hint-entry (not (or (string? raw) (eq? raw #f))))
          (error 'type-error "escape-hint must be a string or #f")
         ) ;
         ((string? raw) raw)
         (else "Esc cancel")
        ) ;cond
      ) ;let
    ) ;define

    (define (%preview-cancellable? title escape-enabled?)
      (and escape-enabled?
        (not (or (equal? title "plan.md")
               (and (string? title) (string-contains? title "Code Review"))
             ) ;or
        ) ;not
      ) ;and
    ) ;define

    (define* (extension-ui-install-selector! app
               key
               title
               value
               answers
               options
               (reply-proc extension-ui-reply!)
             ) ;extension-ui-install-selector!
      (let* ((escape-enabled?
               (not
                 (eq? (cdr (or (assq 'escape options) '(#f . #t))) #f)
               ) ;not
             ) ;escape-enabled?
             (hint-entry (assq 'escape-hint options))
             (validated-hint (%escape-hint-value hint-entry))
             (escape-hint (if escape-enabled? validated-hint #f))
             (escape-no-abort?
               (and (assq 'escape-no-abort options)
                 (eq? (cdr (assq 'escape-no-abort options)) #t)
               ) ;and
             ) ;escape-no-abort?
             (done? #f)
            ) ;
        (define (finish result)
          (unless done?
            (set! done? #t)
            (%pi-app-active-selector-set! app #f #f)
            (reply-proc answers result)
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
                        (%preview-cancellable? title escape-enabled?)
                      ) ;make-markdown-preview
                      (make-selector key title value finish escape-enabled? escape-hint)
                    ) ;if
                  ) ;lambda
                  (lambda (tag . args) #f)
                ) ;catch
              ) ;comp
             ) ;
          (if comp
            (begin
              (component-data-set! comp
                (append (list (cons 'extension-ui-request finish)
                          (cons 'extension-ui-reply answers)
                          (cons 'extension-ui-escape-enabled? escape-enabled?)
                          (cons 'extension-ui-escape-no-abort? escape-no-abort?)
                        ) ;list
                  (if (list? (component-data comp)) (component-data comp) '())
                ) ;append
              ) ;component-data-set!
              (%pi-app-active-selector-set! app comp)
              comp
            ) ;begin
            (finish #f)
          ) ;if
        ) ;let
      ) ;let*
    ) ;define*

    (define (extension-ui-escape-disabled? sel)
      (let ((entry
              (and (component? sel)
                (assq 'extension-ui-escape-enabled?
                  (let ((d (component-data sel)))
                    (if (list? d) d '())
                  ) ;let
                ) ;assq
              ) ;and
            ) ;entry
           ) ;
        (and (pair? entry) (not (cdr entry)))
      ) ;let
    ) ;define

    (define (extension-ui-escape-no-abort? sel)
      (let ((entry
              (and (component? sel)
                (assq 'extension-ui-escape-no-abort?
                  (let ((d (component-data sel)))
                    (if (list? d) d '())
                  ) ;let
                ) ;assq
              ) ;and
            ) ;entry
           ) ;
        (and (pair? entry) (eq? (cdr entry) #t))
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
