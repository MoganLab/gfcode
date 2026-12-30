;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;; /view 交互命令：在 TUI 内只读查看文件或 Git 差异，参数与 gf view 完全一致。
;; 直接在前台复用 gfcode view reader 构造阅读器组件，挂到 active-selector，
;; 不经 Agent、扩展 worker 或队列；后台任务继续运行，Esc 仅关闭阅读器。
;;
;; 当后台问卷或确认请求到达时，handle-questionnaire!/handle-extension-ui!
;; 会替换 active-selector。本模块用模块级缓存暂存被替换的阅读器组件，
;; 请求处理完成后再恢复，从而保留阅读位置与选中文件。
(define-library (gfcode app interactive app-view)
  (export pi-app-view-command? pi-app-submit-view! pi-app-view-active?
    pi-app-view-suspended? pi-app-suspend-view! pi-app-restore-view!
    pi-app-handle-view-escape!
  ) ;export
  (import (scheme base)
    (liii list)
    (liii string)
    (liii tui)
    (liii tui component)
    (gfcode view reader)
    (gfcode app interactive state)
    (gfcode app interactive render)
  ) ;import
  (begin
    (define %pi-app-view-cache #f)

    (define (pi-app-view-command? text)
      (or (string=? text "/view") (string-starts? text "/view "))
    ) ;define

    (define (view-arg-tokens args-text)
      (if (string-null? (string-trim-both args-text)) '() (string-tokenize args-text))
    ) ;define

    (define (view-selector-data reader)
      (let ((data (component-data reader)))
        (if (and (pair? data) (list? data)) (cons 'view data) (list 'view))
      ) ;let
    ) ;define

    (define (pi-app-view-active? app)
      (let ((sel (pi-app-active-selector app)))
        (and (component? sel)
          (let ((data (component-data sel)))
            (and (pair? data) (eq? (car data) 'view))
          ) ;let
        ) ;and
      ) ;let
    ) ;define

    (define (pi-app-view-suspended? app)
      (and %pi-app-view-cache (component? %pi-app-view-cache))
    ) ;define

    (define (pi-app-submit-view! app text)
      (let* ((args-text (if (string=? text "/view") "" (substring text 5 (string-length text)))
             ) ;args-text
             (args (view-arg-tokens args-text))
             (parsed (parse-view-args args))
            ) ;
        (cond ((view-args-help? parsed)
               (editor-set-text! (pi-app-editor app) "")
               (pi-app-flash! app "Usage: /view <file> | /view --ref <ref> | /view -h")
              ) ;
              ((view-args-error parsed)
               (editor-set-text! (pi-app-editor app) "")
               (pi-app-flash! app (view-args-error parsed))
              ) ;
              (else
                (let* ((content (view-content parsed)) (status (vector-ref content 0)))
                  (cond ((eq? status 'error)
                         (editor-set-text! (pi-app-editor app) "")
                         (pi-app-flash! app (vector-ref content 3))
                        ) ;
                        ((eq? status 'no-diff)
                         (editor-set-text! (pi-app-editor app) "")
                         (pi-app-flash! app "No diff.")
                        ) ;
                        ((eq? status 'ok)
                         (editor-set-text! (pi-app-editor app) "")
                         (%open-view-reader! app content)
                        ) ;
                        (else #f)
                  ) ;cond
                ) ;let*
              ) ;else
        ) ;cond
        (pi-app-render! app)
      ) ;let*
    ) ;define

    (define (%open-view-reader! app content)
      (define (finish result)
        (%pi-app-active-selector-set! app #f)
        (set! %pi-app-view-cache #f)
      ) ;define
      (let ((reader (make-view-reader (pi-app-term app) content finish)))
        (component-data-set! reader (view-selector-data reader))
        (set! %pi-app-view-cache #f)
        (%pi-app-active-selector-set! app reader)
      ) ;let
    ) ;define

    (define (pi-app-suspend-view! app)
      (when (pi-app-view-active? app)
        (set! %pi-app-view-cache (pi-app-active-selector app))
        (%pi-app-active-selector-set! app #f #f)
      ) ;when
    ) ;define

    (define (pi-app-restore-view! app)
      (when (and (pi-app-view-suspended? app)
              (not (pi-app-active-selector app)))
        (%pi-app-active-selector-set! app %pi-app-view-cache)
        (set! %pi-app-view-cache #f)
        (pi-app-render! app)
      ) ;when
    ) ;define

    (define (pi-app-handle-view-escape! app)
      (let ((sel (pi-app-active-selector app)))
        (when (and (pi-app-view-active? app) (component? sel))
          (component-handle-input sel 'escape)
        ) ;when
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
