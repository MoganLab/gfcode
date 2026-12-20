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
    (gfcode app interactive views theme)
    (gfcode app interactive state)
    (gfcode app interactive render)
    (gfcode app interactive app-queue)
    (gfcode app interactive plan-constants)
  ) ;import
  (begin
    (define %plan-review-options
      (vector `(("value" . "back")
                ("label" . "Return to conversation (keep executing)"))
        `(("value" . "pause")
          ("label" . "Pause execution and return to plan mode"))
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

    (define (%choice-row box option i w)
      (let ((label (string-append "  " (cdr (assoc "label" option)))))
        (map
          (lambda (part)
            (string-append (if (= i (vector-ref box 1)) %fg-accent %fg-user)
              part
              %ansi-reset
            ) ;string-append
          ) ;lambda
          (wrap-text label w)
        ) ;map
      ) ;let
    ) ;define

    (define (%preview-viewport box)
      (let* ((display-lines (vector-ref box 0))
             (body (vector-ref box 3))
             (total (length display-lines))
            ) ;
        (let* ((max-start (max 0 (- total (max 1 body))))
               (start (max 0 (min (vector-ref box 1) max-start)))
               (shown (min (max 1 body) (max 0 (- total start))))
              ) ;
          (list display-lines start shown total)
        ) ;let*
      ) ;let*
    ) ;define

    (define (%choice-lines box width)
      (let* ((w (max 1 width))
             (opts (vector->list %plan-review-options))
             (border (string-append %fg-border (utf8-make-string w #\─) %ansi-reset))
            ) ;
        (append (list border "")
          (list (string-append %fg-accent "\x1b;[1m Plan execution - what next?\x1b;[0m"))
          '("")
          (apply append
            (map (lambda (opt i) (%choice-row box opt i w)) opts (iota (length opts)))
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

    (define (%preview-lines box width)
      (let* ((w (max 1 width))
             (vp (%preview-viewport box))
             (display-lines (car vp))
             (start (cadr vp))
             (shown (caddr vp))
             (total (cadddr vp))
             (body-lines (take (drop display-lines start) shown))
            ) ;
        (append (list (string-append %fg-border (utf8-make-string w #\─) %ansi-reset) "")
          (list (string-append %fg-accent "\x1b;[1m plan.md\x1b;[0m"))
          '("")
          body-lines
          (list (string-append %fg-dim (format #f "  (~D/~D lines)" total total) %ansi-reset)
          ) ;list
          '("")
          (list (string-append %fg-output
                  " j/k ↑↓ scroll  Enter continue  Esc back"
                  %ansi-reset
                ) ;string-append
          ) ;list
          (list "" (string-append %fg-border (utf8-make-string w #\─) %ansi-reset))
        ) ;append
      ) ;let*
    ) ;define

    (define (%review-render app box comp width)
      (vector-set! box 3 (max 6 (- (cadr (terminal-size (pi-app-term app))) 12)))
      (if (vector-ref box 2) (%choice-lines box width) (%preview-lines box width))
    ) ;define

    (define (%review-finish app on-choice result)
      (%pi-app-active-selector-set! app #f)
      (on-choice result)
      #t
    ) ;define

    (define (%review-handle-nav box k)
      (if (vector-ref box 2)
        (case k
         ((up) (vector-set! box 1 (max 0 (- (vector-ref box 1) 1))))
         ((down)
          (vector-set! box
            1
            (min (- (vector-length %plan-review-options) 1) (+ (vector-ref box 1) 1))
          ) ;vector-set!
         ) ;
         (else #f)
        ) ;case
        (case k
         ((up k) (vector-set! box 1 (max 0 (- (vector-ref box 1) 1))))
         ((down j)
          (let ((max-start (max 0 (- (length (vector-ref box 0)) (vector-ref box 3)))))
            (vector-set! box 1 (min max-start (+ (vector-ref box 1) 1)))
          ) ;let
         ) ;
         (else #f)
        ) ;case
      ) ;if
    ) ;define

    (define (%review-input app box on-choice comp k)
      (case k
       ((escape ctrl-c) (%review-finish app on-choice #f))
       ((enter)
        (if (vector-ref box 2)
          (%review-finish app
            on-choice
            (list-ref (vector->list %plan-review-options) (vector-ref box 1))
          ) ;%review-finish
          (begin
            (vector-set! box 2 #t)
            (vector-set! box 1 0)
            #t
          ) ;begin
        ) ;if
       ) ;
       (else (%review-handle-nav box k) #t)
      ) ;case
    ) ;define

    (define (pi-app-open-plan-review! app lines on-choice)
      (let ((box (vector lines 0 #f 10)))
        (let ((comp (make-component
                      :render (lambda (c w) (%review-render app box c w))
                      :handle-input
                      (lambda (c k) (%review-input app box on-choice c k))
                    ) ;make-component
              ) ;comp
             ) ;
          (component-data-set! comp (list 'plan-review on-choice))
          (%pi-app-active-selector-set! app comp)
        ) ;let
      ) ;let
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

    ;; 回看菜单选择：返回对话不干预；暂停中止当前执行，待任务停止后
    ;; 由主循环提交哨兵参数触发重新规划
    (define (pi-app-handle-plan-review-choice! app choice)
      (let ((value (and (pair? choice) (cdr (assoc "value" choice)))))
        (cond ((equal? value "pause") (pi-app-plan-review-pause! app))
              (else #t)
        ) ;cond
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
