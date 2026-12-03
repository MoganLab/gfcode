(define-library (liii pi app interactive app-completion)
  (export completion-update! completion-input!)
  (import (scheme base)
    (liii tui)
    (liii path)
    (liii pi app interactive state)
    (liii pi app interactive slash-command-menu)
    (liii pi app interactive completion-context)
    (liii pi app interactive completion-edit)
    (liii pi app interactive path-completion)
  ) ;import
  (begin
    (define (field obj k)
      (cdr (assoc k obj))
    ) ;define
    (define (current? ed s)
      (and (equal? (editor-lines ed) (field s 'lines))
        (equal? (editor-cursor ed) (list (field s 'row) (field s 'col)))
      ) ;and
    ) ;define
    (define (path-items app req)
      (let ((query (pi-app-completion-query app)))
        (if query
          (query req)
          (path-completion-items (field req 'cwd)
            (path-home)
            (caddr (field req 'context))
          ) ;path-completion-items
        ) ;if
      ) ;let
    ) ;define
    (define (menu-for app req ctx)
      (case (car ctx)
            ((command)
             (let ((matches (pi-slash-command-matches (cadr ctx)
                              (pi-app-skills app)
                              (pi-app-enable-skill-commands? app)
                            ) ;pi-slash-command-matches
                   ) ;matches
                  ) ;
               (and matches (make-pi-slash-command-menu matches))
             ) ;let
            ) ;
            ((path)
             (let ((items (path-items app req)))
               (and (pair? items) (make-select-list items 5))
             ) ;let
            ) ;
            (else #f)
      ) ;case
    ) ;define
    (define (accept! app ed execute)
      (let* ((s (%pi-app-completion app))
             (ctx (field s 'context))
             (item (select-list-selected-item (field s 'menu)))
            ) ;
        (%pi-app-completion-set! app #f)
        (when (and item (current? ed s))
          (let ((value (field item 'value)) (command? (eq? (car ctx) 'command)))
            (if (and execute command?)
              (execute app (string-append "/" value))
              (let ((plan (completion-edit-plan (field s 'lines)
                            (field s 'row)
                            (field s 'col)
                            ctx
                            value
                            (and (not command?) (field item 'directory?))
                          ) ;completion-edit-plan
                    ) ;plan
                   ) ;
                ;; 原子替换会同步调用 on-change；这一次变更只更新边框，不重开菜单。
                (dynamic-wind (lambda () (%pi-app-completion-set! app 'editing))
                  (lambda () (apply-completion-edit! ed plan))
                  (lambda () (%pi-app-completion-set! app #f))
                ) ;dynamic-wind
              ) ;let
            ) ;if
          ) ;let
        ) ;when
      ) ;let*
    ) ;define
    (define (completion-update! app ed trigger)
      (let ((old (%pi-app-completion app)))
        (unless (eq? old 'editing)
          (let* ((reason
                   (if
                     (and (eq? trigger 'natural) old (eq? 'path (car (field old 'context))))
                     'refresh
                     trigger
                   ) ;if
                 ) ;reason
                 (lines (editor-lines ed))
                 (pos (editor-cursor ed))
                 (ctx (completion-context lines (car pos) (cadr pos) reason))
                 (req `((reason . ,reason)
                        (context . ,ctx)
                        (lines . ,lines)
                        (row . ,(car pos))
                        (col . ,(cadr pos))
                        (cwd . ,(pi-app-completion-cwd app)))
                 ) ;req
                 (menu (and ctx (menu-for app req ctx)))
                ) ;
            (%pi-app-completion-set! app (and menu (cons (cons 'menu menu) req)))
            (when
              (and menu
                (eq? reason 'tab)
                (eq? (car ctx) 'path)
                (= 1 (length (select-list-items menu)))
              ) ;and
              (accept! app ed #f)
            ) ;when
          ) ;let*
        ) ;unless
      ) ;let
    ) ;define
    (define (completion-input! app ed key submit!)
      (let ((menu (pi-app-completion-menu app)))
        (cond ((and (not menu) (eq? key 'tab)) (completion-update! app ed 'tab) #t)
              ((and menu (memq key '(tab enter)))
               (accept! app ed (and (eq? key 'enter) submit!))
               #t
              ) ;
              ((and menu (eq? key 'escape)) (%pi-app-completion-set! app #f) #t)
              ((and menu (memq key '(up down))) (component-handle-input menu key))
              ((and menu (memq key '(page-up page-down)))
               (let ((delta (if (eq? key 'page-up) -5 5)))
                 (select-list-set-selected-index! menu
                   (+ delta (select-list-selected-index menu))
                 ) ;select-list-set-selected-index!
                 #t
               ) ;let
              ) ;
              (else
                (let* ((result (component-handle-input ed key)) (s (%pi-app-completion app)))
                  (when (and s (not (current? ed s)))
                    (%pi-app-completion-set! app #f)
                  ) ;when
                  result
                ) ;let*
              ) ;else
        ) ;cond
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
