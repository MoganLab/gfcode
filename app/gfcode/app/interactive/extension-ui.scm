(define-library (gfcode app interactive extension-ui)
  (export make-extension-ui handle-extension-ui!)
  (import (scheme base)
    (liii go)
    (liii list)
    (liii tui)
    (liii tui component)
    (liii unicode)
    (only (liii tui text-width) wrap-text)
    (gfcode app interactive views theme)
    (gfcode app interactive state)
  ) ;import
  (begin
    (define (make-extension-ui events answers)
      (define (dispatch key wait?)
        (lambda args
          (and (chan-send! events (cons 'extension_ui (cons key args)) 2000)
            (if wait? (chan-recv! answers) #t)
          ) ;and
        ) ;lambda
      ) ;define
      (list (cons 'select (dispatch 'select #t))
        (cons 'editor (dispatch 'editor #t))
        (cons 'status (dispatch 'status #f))
        (cons 'widget (dispatch 'widget #f))
      ) ;list
    ) ;define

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

    (define (handle-extension-ui! app key title value)
      (let* ((state (%pi-app-extension-ui app)) (answers (vector-ref state 0)))
        (define (finish result)
          (%pi-app-active-selector-set! app #f)
          (chan-send! answers result 1000)
          #t
        ) ;define
        (cond
         ((memq key '(status widget))
          (let* ((id (cons key title))
                 (items
                   (remove (lambda (p) (equal? id (car p))) (vector-ref state 1))
                 ) ;items
                ) ;
            (vector-set! state 1 (if value (append items (list (cons id value))) items))
          ) ;let*
         ) ;
         ((pi-app-active-selector app) (chan-send! answers #f 1000))
         (else
           (let* ((select? (eq? key 'select))
                  (index 0)
                  (ed (and (not select?) (make-text-input value :multiline #t :focused #t)))
                 ) ;
             (define (render comp width)
               (if select?
                 (choice-lines title value index width)
                 (cons title (component-render ed width))
               ) ;if
             ) ;define
             (define (input comp k)
               (case k
                ((escape ctrl-c) (finish #f))
                ((enter)
                 (finish (if select? (and (pair? value) (list-ref value index)) (editor-text ed))
                 ) ;finish
                ) ;
                (else
                  (if select?
                    (set! index (move-index k index (length value)))
                    (component-handle-input ed k)
                  ) ;if
                  #t
                ) ;else
               ) ;case
             ) ;define
             (%pi-app-active-selector-set! app
               (make-component :render render :handle-input input)
             ) ;%pi-app-active-selector-set!
           ) ;let*
         ) ;else
        ) ;cond
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
