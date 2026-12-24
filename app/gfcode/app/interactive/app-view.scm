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
    ;; 模块级缓存：被后台交互请求临时替换的阅读器组件（#f 表示无缓存）。
    ;; 交互模式同一时刻只有一个 app 实例，模块级状态足够。
    (define %pi-app-view-cache #f)

    ;; /view 接受参数："/view"、"/view <file>"、"/view --ref <ref>"、
    ;; "/view -h"、"/view --help"。不带斜杠的纯文本不匹配。
    (define (pi-app-view-command? text)
      (or (string=? text "/view") (string-starts? text "/view "))
    ) ;define

    ;; 把 /view 后面的原始参数文本拆成 gf view 的参数列表。
    ;; 沿用 string-tokenize（与 /review 等斜杠命令一致）：
    ;; 按空格分割、压缩连续空白、忽略引号。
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

    ;; 阅读器被后台请求临时替换时，缓存非空表示处于挂起状态。
    (define (pi-app-view-suspended? app)
      (and %pi-app-view-cache (component? %pi-app-view-cache))
    ) ;define

    ;; 打开 /view 阅读：解析参数、加载内容并安装阅读器组件。
    ;; - 帮助：flash 提示，不打开阅读器。
    ;; - 无差异：flash 提示 "No diff."，不打开阅读器。
    ;; - 错误：flash 提示错误信息。
    ;; - 成功：安装阅读器组件到 active-selector。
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

    ;; 后台问卷/确认请求到达时，暂存当前阅读器并释放 active-selector。
    (define (pi-app-suspend-view! app)
      (when (pi-app-view-active? app)
        (set! %pi-app-view-cache (pi-app-active-selector app))
        (%pi-app-active-selector-set! app #f)
      ) ;when
    ) ;define

    ;; 后台请求处理完成后恢复挂起的阅读器。
    (define (pi-app-restore-view! app)
      (when (pi-app-view-suspended? app)
        (%pi-app-active-selector-set! app %pi-app-view-cache)
        (set! %pi-app-view-cache #f)
        (pi-app-render! app)
      ) ;when
    ) ;define

    ;; Esc 在阅读器激活时仅关闭阅读器，不发送 abort 信号中断后台任务。
    (define (pi-app-handle-view-escape! app)
      (let ((sel (pi-app-active-selector app)))
        (when (and (pi-app-view-active? app) (component? sel))
          (component-handle-input sel 'escape)
        ) ;when
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
