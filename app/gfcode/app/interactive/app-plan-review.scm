;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 执行态 /plan 非阻塞回看：复用 plan.md 预览组件阅读计划全文，
;; 阅读期间后台任务继续运行。退出阅读提供两个选项：返回对话继续执行、
;; 暂停执行重新进入规划模式。返回与 Esc 均不中止后台任务；仅“暂停”
;; 才中止当前执行，待任务停止后提交哨兵参数触发重新规划。
(define-library (gfcode app interactive app-plan-review)
  (export pi-app-open-plan-review! pi-app-plan-review-active?
    pi-app-plan-review-pause! pi-app-try-plan-review! %plan-review-options
  ) ;export
  (import (scheme base)
    (liii list)
    (liii string)
    (liii tui)
    (liii tui component)
    (liii unicode)
    (only (liii tui text-width) wrap-text)
    (liii pi agent queue)
    (liii pi code core extensions)
    (gfcode view preview)
    (gfcode app interactive views theme)
    (gfcode app interactive state)
    (gfcode app interactive render)
    (gfcode app interactive app-queue)
    (gfcode app interactive plan-constants)
    (gfcode app interactive plan-save)
  ) ;import
  (begin
    (define %plan-review-options
      (vector `(("value" . "back")
                ("label" . "Return to conversation (keep executing)"))
        `(("value" . "pause")
          ("label" . "Pause execution and return to plan mode"))
        `(("value" . "save") ("label" . "Save plan.md as:"))
      ) ;vector
    ) ;define

    (define (pi-app-plan-review-active? app)
      (let ((sel (pi-app-active-selector app)))
        (and (component? sel)
          (let ((data (component-data sel)))
            (and (pair? data) (eq? (car data) 'plan-review))
          ) ;let
        ) ;and
      ) ;let
    ) ;define

    (define (%choice-row index option i w)
      (let ((label (string-append "  " (cdr (assoc "label" option)))))
        (map
          (lambda (part)
            (string-append (if (= i index) %fg-accent %fg-user) part %ansi-reset)
          ) ;lambda
          (wrap-text label w)
        ) ;map
      ) ;let
    ) ;define

    (define (%choice-lines index width)
      (let* ((w (max 1 width))
             (opts (vector->list %plan-review-options))
             (border (string-append %fg-border (utf8-make-string w #\─) %ansi-reset))
            ) ;
        (append (list border "")
          (list (string-append %fg-accent "\x1b;[1m Plan execution - what next?\x1b;[0m"))
          '("")
          (apply append
            (map (lambda (opt i) (%choice-row index opt i w)) opts (iota (length opts)))
          ) ;apply
          '("")
          (list (string-append %fg-output
                  " ↑↓ navigate  Enter select  Esc back"
                  %ansi-reset
                ) ;string-append
          ) ;list
          (list "" border)
        ) ;append
      ) ;let*
    ) ;define

    (define (%make-choice-menu finish)
      (let ((index 0))
        (define (input comp key)
          (case key
           ((escape ctrl-c) (finish #f))
           ((enter) (finish (vector-ref %plan-review-options index)))
           ((up) (set! index (max 0 (- index 1))))
           ((down)
            (set! index (min (- (vector-length %plan-review-options) 1) (+ index 1)))
           ) ;
          ) ;case
          #t
        ) ;define
        (make-component
          :render       (lambda (comp width) (%choice-lines index width))
          :handle-input input
        ) ;make-component
      ) ;let
    ) ;define

    (define (pi-app-open-plan-review! app lines on-choice)
      (define (install! comp)
        ;; 保留预览组件携带的 (preview-mode . proc) 全屏查询槽位，使整帧渲染
        ;; 在全屏回看时仍能隐藏应用页脚。
        (let* ((data (component-data comp))
               (mode-slot
                 (and (pair? data)
                   (find
                     (lambda (x) (and (pair? x) (eq? (car x) 'preview-mode)))
                     data
                   ) ;find
                 ) ;and
               ) ;mode-slot
               (base (if mode-slot
                       (list 'plan-review on-choice 'read-only-preview mode-slot)
                       (list 'plan-review on-choice 'read-only-preview)
                     ) ;if
               ) ;base
              ) ;
          (component-data-set! comp base)
        ) ;let*
        (%pi-app-active-selector-set! app comp)
      ) ;define
      (define (finish result)
        (let ((value (and (pair? result) (cdr (assoc "value" result)))))
          (if (equal? value "save")
            (save-plan!)
            (begin
              (%pi-app-active-selector-set! app #f)
              (on-choice result)
            ) ;begin
          ) ;if
        ) ;let
      ) ;define
      (define (return-to-conversation)
        (finish #f)
      ) ;define
      (define (save-plan!)
        (let* ((markdown (string-join lines "\n"))
               (cwd (or (pi-app-completion-cwd app) "."))
               (comp
                 (make-plan-save-component markdown
                   cwd
                   (lambda (result)
                     (when (string? result)
                       (pi-app-flash! app (string-append "Plan saved to " result "."))
                     ) ;when
                     (return-to-conversation)
                   ) ;lambda
                 ) ;make-plan-save-component
               ) ;comp
              ) ;
          (component-data-set! comp (list 'plan-review on-choice 'plan-save))
          (%pi-app-active-selector-set! app comp)
        ) ;let*
      ) ;define
      (define (after-preview continue?)
        (if continue? (install! (%make-choice-menu finish)) (finish #f))
      ) ;define
      (install! (make-markdown-preview (pi-app-term app)
                  "plan.md"
                  lines
                  after-preview
                  :height       'full
                  :cancellable? #f
                ) ;make-markdown-preview
      ) ;install!
    ) ;define

    (define (pi-app-plan-review-pause! app)
      (when (pi-queue-busy? (pi-app-queue app))
        (%pi-app-plan-pause-pending?-set! app #t)
        (pi-app-handle-escape! app)
      ) ;when
    ) ;define

    ;; 执行态无参数 /plan：队列忙碌且有缓存的计划快照时打开非阻塞回看，
    ;; 由前台直接渲染，不派发到 worker（避免与运行中的执行任务争用 goroutine）。
    ;; 返回 #t 表示已接管，#f 表示交由常规扩展命令路径处理。
    (define (pi-app-try-plan-review! app command args)
      (let ((name (extension-command-def-name command)))
        (and (or (equal? name "plan") (equal? name "/plan"))
          (string-null? args)
          (pi-queue-busy? (pi-app-queue app))
          (let ((snapshot (%pi-app-plan-snapshot app)))
            (and (pair? snapshot)
              (begin
                (pi-app-open-plan-review! app
                  snapshot
                  (lambda (choice) (pi-app-handle-plan-review-choice! app choice))
                ) ;pi-app-open-plan-review!
                (editor-set-text! (pi-app-editor app) "")
                (pi-app-render! app)
                #t
              ) ;begin
            ) ;and
          ) ;let
        ) ;and
      ) ;let
    ) ;define

    ;; 回看菜单选择：返回对话不干预；保存打开另存组件后返回对话；
    ;; 暂停中止当前执行，待任务停止后由主循环提交哨兵参数触发重新规划
    (define (pi-app-handle-plan-review-choice! app choice)
      (let ((value (and (pair? choice) (cdr (assoc "value" choice)))))
        (cond ((equal? value "pause") (pi-app-plan-review-pause! app))
              ((equal? value "save") #t)
              (else #t)
        ) ;cond
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
