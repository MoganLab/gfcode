(define-library (gfcode app interactive app-completion)
  (export completion-update! completion-input! completion-poll!)
  (import (scheme base)
    (liii tui)
    (gfcode app interactive state)
    (gfcode app interactive slash-command-menu)
    (gfcode app interactive completion-context)
    (gfcode app interactive completion-edit)
  ) ;import
  (begin
    (define (field obj k)
      (cdr (assoc k obj))
    ) ;define
    (define (current? app ed s)
      (and (eq? ed (pi-app-editor app))
        (not (pi-app-active-selector app))
        (equal? (field s 'cwd) (pi-app-completion-cwd app))
        (or (not (assoc 'id s)) ((%pi-app-completion-jobs app) 'current? (field s 'id)))
        (equal? (editor-lines ed) (field s 'lines))
        (equal? (editor-cursor ed) (list (field s 'row) (field s 'col)))
      ) ;and
    ) ;define
    (define (cancel! app)
     ((%pi-app-completion-jobs app) 'cancel)
     (%pi-app-completion-set! app #f)
    ) ;define
    (define (completion-poll! app)
      (let* ((jobs (%pi-app-completion-jobs app))
             (s (%pi-app-completion app))
             (ed (pi-app-editor app))
            ) ;
        (cond
         ((and (pair? s) (not (current? app ed s))) (cancel! app) #t)
         ((jobs 'poll)
          =>
          (lambda (r)
            (and (pair? s)
              (assoc 'id s)
              (= (car r) (field s 'id))
              (begin
                (%pi-app-completion-set! app #f)
                (case (cadr r)
                      ((items) (install-items! app ed (cddr s) (cddr r)))
                      ((unavailable)
                       (when (jobs 'warn?)
                         (pi-app-flash! app "@ search requires fd or fdfind")
                       ) ;when
                      ) ;
                ) ;case
                #t
              ) ;begin
            ) ;and
          ) ;lambda
         ) ;
         (else #f)
        ) ;cond
      ) ;let*
    ) ;define
    (define (install-items! app ed req items)
      (when (pair? items)
        (%pi-app-completion-set! app (cons (cons 'menu (make-select-list items 5)) req))
        (when (and (eq? (field req 'reason) 'tab) (null? (cdr items)))
          (accept! app ed #f)
        ) ;when
      ) ;when
    ) ;define
    (define (request-files! app ed req previous-menu)
      (let ((query (pi-app-completion-query app)))
        (if query
          (install-items! app ed req (query req))
          (let ((id ((%pi-app-completion-jobs app) 'request req)))
            (when id
              (%pi-app-completion-set! app (append `((menu . ,previous-menu)
                                                     (id . ,id)) req))
            ) ;when
          ) ;let
        ) ;if
      ) ;let
    ) ;define
    (define (menu-for app ctx)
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
            (else #f)
      ) ;case
    ) ;define
    (define (accept! app ed execute)
      (let* ((s (%pi-app-completion app))
             (ctx (field s 'context))
             (item (select-list-selected-item (field s 'menu)))
            ) ;
        (%pi-app-completion-set! app #f)
        (when (and item (current? app ed s))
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
                 (menu (and ctx (menu-for app ctx)))
                 (previous-menu
                   (and ctx
                     (eq? (car ctx) 'at-file)
                     (pair? old)
                     (eq? (car (field old 'context)) 'at-file)
                     (field old 'menu)
                   ) ;and
                 ) ;previous-menu
                ) ;
            (cancel! app)
            (unless (pi-app-active-selector app)
              (cond
                (menu (%pi-app-completion-set! app (cons (cons 'menu menu) req)))
                ((and ctx (memq (car ctx) '(at-file path)))
                 (request-files! app ed req previous-menu)
                ) ;
              ) ;cond
            ) ;unless
          ) ;let*
        ) ;unless
      ) ;let
    ) ;define
    (define (completion-input! app ed key submit!)
      (let ((menu (pi-app-completion-menu app)))
        (cond ((and (not menu) (eq? key 'tab)) (completion-update! app ed 'tab) #t)
              ((and menu (memq key '(tab enter)))
               ;; 刷新中的菜单仅用于显示，不能用旧候选替换新查询。
               (unless (assoc 'id (%pi-app-completion app))
                 (accept! app ed (and (eq? key 'enter) submit!))
               ) ;unless
               #t
              ) ;
              ((and (%pi-app-completion app) (eq? key 'escape)) (cancel! app) #t)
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
                  (when (and s (not (current? app ed s)))
                    (cancel! app)
                  ) ;when
                  result
                ) ;let*
              ) ;else
        ) ;cond
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
