(define-library (liii pi app interactive questionnaire)
  (export make-questionnaire-port handle-questionnaire! dismiss-questionnaire!)
  (import (scheme base)
    (liii go)
    (liii uuid)
    (liii json)
    (liii list)
    (liii string)
    (liii tui)
    (liii unicode)
    (only (liii pi app interactive views theme)
      %fg-accent
      %fg-border
      %fg-output
      %ansi-reset
    ) ;only
    (liii tui component)
    (liii pi app interactive state)
  ) ;import
  (begin
    (define (make-questionnaire-port events)
      (lambda (qs timeout)
        (let ((id (uuid4))
              (reply (make-chan 1))
              (timeout-ms
                (max 1 (inexact->exact (round (* 1000 timeout))))
              ) ;timeout-ms
             ) ;
          (dynamic-wind (lambda () #f)
            (lambda ()
              (and (chan-send! events (list 'questionnaire id reply qs) 2000)
                (let ((r (chan-recv! reply timeout-ms #f)))
                  (and (pair? r) (equal? id (car r)) (cadr r))
                ) ;let
              ) ;and
            ) ;lambda
            (lambda ()
              (chan-close! reply)
              (chan-send! events (list 'questionnaire_end id) 2000)
            ) ;lambda
          ) ;dynamic-wind
        ) ;let
      ) ;lambda
    ) ;define
    (define (dismiss-questionnaire! app id)
      (let* ((sel (pi-app-active-selector app)) (data (and sel (component-data sel))))
        (when
          (and (pair? data)
            (eq? (car data) 'questionnaire)
            (or (not id) (equal? id (cadr data)))
          ) ;and
          ((caddr data) #f)
        ) ;when
      ) ;let*
    ) ;define
    (define (handle-questionnaire! app id reply qs)
      (let* ((n (vector-length qs))
             (answers (make-vector n #f))
             (tab 0)
             (choices #f)
             (ed #f)
            ) ;
        (define (send value)
          (catch #t (lambda () (chan-try-send! reply (list id value))) (lambda _ #f))
        ) ;define
        (define (finish value)
          (%pi-app-active-selector-set! app #f)
          (send value)
          #t
        ) ;define
        (define (q)
          (vector-ref qs tab)
        ) ;define
        (define (opts)
          (json-ref (q) "options")
        ) ;define
        (define (paint color text)
          (string-append color text %ansi-reset)
        ) ;define
        (define (muted text)
          (paint %fg-output text)
        ) ;define
        (define (build-choices)
          (let ((items
                  (map
                    (lambda (o)
                      (list (cons 'label (json-ref o "label"))
                        (cons 'description (json-ref-string o "description" ""))
                      ) ;list
                    ) ;lambda
                    (vector->list (opts))
                  ) ;map
                ) ;items
               ) ;
            (make-select-list
              (if (json-ref-boolean (q) "allowOther" #t)
                (append items '(((label . "Type something…"))))
                items
              ) ;if
              10
              :min-primary-column-width 12
              :max-primary-column-width 64
              :selected-text            (lambda (s) (paint %fg-accent s))
              :description-text         muted
              :scroll-text              muted
            ) ;make-select-list
          ) ;let
        ) ;define
        (define (move t)
          (set! tab (min n (max 0 t)))
          (set! choices (and (< tab n) (build-choices)))
          (set! ed #f)
        ) ;define
        (define (save v)
          (vector-set! answers tab v)
          (if (= n 1) (finish answers) (move (+ tab 1)))
        ) ;define
        (define (render comp width)
          (let* ((border (paint %fg-border (utf8-make-string (max 1 width) #\─)))
                 (answered
                   (length (filter (lambda (v) v) (vector->list answers)))
                 ) ;answered
                 (title
                   (if (= n 1)
                     "Questionnaire"
                     (string-append "Questionnaire  "
                       (muted (format #f "~D/~D answered" answered n))
                     ) ;string-append
                   ) ;if
                 ) ;title
                 (hint (cond (ed "enter to save")
                             ((= tab n) "enter to submit")
                             (else "↑↓ to navigate · enter to select")
                       ) ;cond
                 ) ;hint
                ) ;
            (append (list border "" title "")
              (cond
               ((= tab n)
                (list (if (= n answered)
                        "Submit your answers?"
                        "Answer each question before submitting."
                      ) ;if
                ) ;list
               ) ;
               (else
                 (append
                   (if (> n 1) (list (muted (json-ref (q) "label"))) '())
                   (list (json-ref (q) "prompt") "")
                   (component-render (or ed choices) width)
                 ) ;append
               ) ;else
              ) ;cond
              (list ""
                (muted
                  (string-append "  "
                    hint
                    (if (and (> n 1) (not ed)) " · ←→ questions" "")
                    " · esc to cancel"
                  ) ;string-append
                ) ;muted
                border
              ) ;list
            ) ;append
          ) ;let*
        ) ;define
        (define (enter)
          (cond
           ((= tab n)
            (when (every (lambda (x) x) (vector->list answers))
              (finish answers)
            ) ;when
           ) ;
           (ed
             (let ((s (string-trim-both (editor-text ed))))
               (unless (string-null? s)
                 (save s)
               ) ;unless
             ) ;let
           ) ;ed
           ((< (select-list-selected-index choices) (vector-length (opts)))
            (save (select-list-selected-index choices))
           ) ;
           (else (set! ed (make-text-input "" :focused #t)))
          ) ;cond
        ) ;define
        (define (input comp key)
          (cond ((memq key '(escape ctrl-c)) (finish #f))
                ((eq? key 'enter) (enter))
                (ed (component-handle-input ed key))
                ((eq? key 'left) (move (- tab 1)))
                ((eq? key 'right) (move (+ tab 1)))
                ((= tab n) #t)
                ((memq key '(up down)) (component-handle-input choices key))
          ) ;cond
          #t
        ) ;define
        (cond ((chan-closed? reply) #f)
              ((pi-app-active-selector app) (send #f))
              (else (move 0)
                (let ((comp (make-component :render render :handle-input input)))
                  (component-data-set! comp (list 'questionnaire id finish))
                  (%pi-app-active-selector-set! app comp)
                ) ;let
              ) ;else
        ) ;cond
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
