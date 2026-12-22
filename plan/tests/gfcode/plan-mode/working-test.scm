;; working
;; 在虚拟终端检查 Plan 菜单后的 Working 边框与待办清单。
;;
;; 语法
;; ----
;; (check-plan-ui choice stop-reason)
;;
;; 参数
;; ----
;; choice 为菜单选项下标；stop-reason 为执行请求的停止原因。
;;
;; 返回值
;; ----
;; Execute 逐步续跑且只完成一次；完成、中止或 Stay 后恢复空闲。
;; check-plan-auto 验证 --plan --auto：生成计划后不弹预览与问卷，直接执行并续跑至完成。
(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (liii json)
  (liii tui)
  (liii path)
  (liii uuid)
  (liii pi ai message)
  (liii pi agent queue)
  (liii pi code core extensions)
  (liii pi code core compaction session)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
  (gfcode app interactive worker)
) ;import
(check-set-mode! 'report-failed)

(define (check-plan-ui choice stop-reason)
  (let* ((reg (make-extension-registry))
         (calls 0)
         (app (make-pi-app :terminal (make-virtual-terminal :width 90 :height 32)))
         (events (pi-app-event-chan app))
         (file (path->string (path-join (path-temp-dir) (uuid4))))
        ) ;
    (define (visible? text)
      (any (lambda (line) (string-contains? line text))
        (alt-screen-lines (pi-app-screen app))
      ) ;any
    ) ;define
    (define (request p c msgs sp tools emit timeout)
      (set! calls (+ calls 1))
      (when (> calls 4)
        (error "Unexpected model request")
      ) ;when
      (cond
       ((= calls 1)
        (pi-assistant-message (list (pi-text-block "Plan:\n1. Inspect file\n2. Check result\n3. Report findings")
                              ) ;list
          :stop-reason "stop"
        ) ;pi-assistant-message
       ) ;
       (else (pi-app-poll-events! app)
         (let* ((step (- calls 1))
                (index (- step 1))
                (widget-todo (list-ref '("☐ #1  Inspect file"
                                         "☐ #2  Check result"
                                         "☐ #3  Report findings")
                               index
                             ) ;list-ref
                ) ;widget-todo
                (prompt-todo (list-ref '("1. ☐ Inspect file"
                                         "2. ☐ Check result"
                                         "3. ☐ Report findings")
                               index
                             ) ;list-ref
                ) ;prompt-todo
                (text (if (equal? stop-reason "stop") (format #f "[DONE:~D]" step) ""))
               ) ;
           (check (visible? widget-todo) => #t)
           (check (visible? "Working") => #t)
           (let* ((screen (map strip-ansi (alt-screen-lines (pi-app-screen app))))
                  (todo-row (list-index (lambda (line) (string-contains? line widget-todo)) screen)
                  ) ;todo-row
                  (working-row (list-index (lambda (line) (string-contains? line "Working")) screen)
                  ) ;working-row
                 ) ;
             (check (and todo-row working-row (< todo-row working-row)) => #t)
           ) ;let*
           (check (string-contains? sp prompt-todo) => #t)
           (pi-assistant-message (list (pi-text-block text)) :stop-reason stop-reason)
         ) ;let*
       ) ;else
      ) ;cond
    ) ;define
    (define (cards)
      (map (lambda (e) (json-ref e "customType"))
        (filter (lambda (e) (equal? "custom_message" (json-ref e "type")))
          (pi-read-session-entries file)
        ) ;filter
      ) ;map
    ) ;define
    (dynamic-wind (lambda () #t)
      (lambda ()
        (check (cdr (assq 'status (pi-load-extension "gfcode/plan-mode/index.scm" reg)))
          =>
          'ok
        ) ;check
        (for-each
          (lambda (fn) (fn '() '((plan . #t))))
          (extension-registry-augmenters-list reg)
        ) ;for-each
        (pi-queue-set-busy! (pi-app-queue app))
        (pi-tui-run-worker '((no-skills . #t) (no-auto-compact . #t))
          (list '(provider . "deepseek")
            '(model-id . "fixture")
            '(models-store ("deepseek" ("models" (("id" . "fixture")))))
            '(api-key . "test")
            '(tools "read")
            (cons 'registry reg)
            (cons 'config-dir (path-temp-dir))
            (cons 'request-fn request)
            (cons 'extension-ui
              (cons (cons 'preview (lambda args #t))
                (cons (cons 'custom
                        (lambda (factory-name args)
                          (check factory-name => "questionnaire")
                          (vector choice)
                        ) ;lambda
                      ) ;cons
                  (make-extension-ui events #f)
                ) ;cons
              ) ;cons
            ) ;cons
          ) ;list
          "plan"
          events
          file
        ) ;pi-tui-run-worker
        (pi-app-poll-events! app)
        (check (visible? "Working") => #f)
        (cond ((= choice 2) (check calls => 1) (check (cards) => '()))
              ((equal? stop-reason "aborted")
               (check calls => 2)
               (check (cards) => '("plan-todo-list" "plan-mode-execute"))
               (check (visible? "Aborted") => #t)
               (check (visible? "☐ #1  Inspect file") => #t)
              ) ;
              (else (check calls => 4)
                (check (cards)
                  =>
                  '("plan-todo-list" "plan-mode-execute" "plan-mode-continue"
                    "plan-mode-continue" "plan-complete")
                ) ;check
              ) ;else
        ) ;cond
      ) ;lambda
      (lambda () (when (file-exists? file) (delete-file file)))
    ) ;dynamic-wind
  ) ;let*
) ;define
(check-plan-ui 0 "stop")
(check-plan-ui 0 "aborted")
;; Stay in plan mode（新菜单第 3 项，索引 2）：不执行，保留计划
(check-plan-ui 2 "stop")

;; --plan --auto：生成计划后跳过预览与决策问卷，直接执行至完成

(define (check-plan-auto)
  (let* ((reg (make-extension-registry))
         (calls 0)
         (app (make-pi-app :terminal (make-virtual-terminal :width 90 :height 32)))
         (events (pi-app-event-chan app))
         (file (path->string (path-join (path-temp-dir) (uuid4))))
        ) ;
    (define (visible? text)
      (any (lambda (line) (string-contains? line text))
        (alt-screen-lines (pi-app-screen app))
      ) ;any
    ) ;define
    (define (request p c msgs sp tools emit timeout)
      (set! calls (+ calls 1))
      (when (> calls 4)
        (error "Unexpected model request")
      ) ;when
      (cond
       ((= calls 1)
        ;; 自动模式不提供 question 工具
        (check (member "question" tools) => #f)
        (pi-assistant-message (list (pi-text-block "Plan:\n1. Inspect file\n2. Report"))
          :stop-reason "stop"
        ) ;pi-assistant-message
       ) ;
       (else (pi-app-poll-events! app)
         (let* ((step (- calls 1)) (text (format #f "[DONE:~D]" step)))
           (pi-assistant-message (list (pi-text-block text)) :stop-reason "stop")
         ) ;let*
       ) ;else
      ) ;cond
    ) ;define
    (define (cards)
      (map (lambda (e) (json-ref e "customType"))
        (filter (lambda (e) (equal? "custom_message" (json-ref e "type")))
          (pi-read-session-entries file)
        ) ;filter
      ) ;map
    ) ;define
    (dynamic-wind (lambda () #t)
      (lambda ()
        (check (cdr (assq 'status (pi-load-extension "gfcode/plan-mode/index.scm" reg)))
          =>
          'ok
        ) ;check
        (for-each
          (lambda (fn) (fn '() '((plan . #t) (auto . #t))))
          (extension-registry-augmenters-list reg)
        ) ;for-each
        (pi-queue-set-busy! (pi-app-queue app))
        (pi-tui-run-worker '((no-skills . #t) (no-auto-compact . #t))
          (list '(provider . "deepseek")
            '(model-id . "fixture")
            '(models-store ("deepseek" ("models" (("id" . "fixture")))))
            '(api-key . "test")
            '(tools "read" "question")
            (cons 'registry reg)
            (cons 'config-dir (path-temp-dir))
            (cons 'request-fn request)
            (cons 'extension-ui
              (cons (cons 'preview (lambda args #t))
                (cons (cons 'custom (lambda args (error "Auto mode must not open question")))
                  (make-extension-ui events #f)
                ) ;cons
              ) ;cons
            ) ;cons
          ) ;list
          "plan"
          events
          file
        ) ;pi-tui-run-worker
        (pi-app-poll-events! app)
        (check calls => 3)
        (check (cards)
          =>
          '("plan-todo-list" "plan-mode-execute" "plan-mode-continue"
            "plan-complete")
        ) ;check
      ) ;lambda
      (lambda () (when (file-exists? file) (delete-file file)))
    ) ;dynamic-wind
  ) ;let*
) ;define
(check-plan-auto)

(check-report)
