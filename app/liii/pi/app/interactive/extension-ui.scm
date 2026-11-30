(define-library (liii pi app interactive extension-ui)
  (export make-extension-ui handle-extension-ui!)
  (import (scheme base)
    (liii go)
    (liii list)
    (liii tui)
    (liii tui component)
    (liii pi app interactive state)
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

    (define (choice-lines options index)
      (let ((selected (and (pair? options) (list-ref options index))))
        (map
          (lambda (v) (string-append (if (equal? v selected) "> " "  ") v))
          options
        ) ;map
      ) ;let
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
               (cons title (if select? (choice-lines value index) (component-render ed width)))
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
