;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License.

;; `gf view` 与交互式 /view 共用的参数校验、内容加载与阅读器构造逻辑。
;; 两个入口采用完全相同的参数规则（-h/--help、--ref <ref> 或单个文件），
;; 不依赖 Pi 应用状态：CLI 自行管理终端事件循环，交互模式把返回的只读
;; 组件挂到 active-selector，由主循环驱动渲染与按键。
(define-library (gfcode view reader)
  (export view-usage-text view-help-text view-args? parse-view-args
    view-args-help? view-args-ref view-args-file view-args-error
    make-view-reader view-content view-plain-text
  ) ;export
  (import (scheme base)
    (only (liii path) path-name)
    (only (liii string)
      string-split
      string-remove-suffix
      string-starts?
      string-trim-both
    ) ;only
    (only (liii pi code utils shell) sanitize-display-text)
    (gfcode view git)
    (gfcode view file)
    (gfcode view preview)
    (gfcode view diff-preview)
  ) ;import
  (begin
    (define view-usage-text "Usage: gf view <file>\n       gf view --ref <ref>\n")

    (define view-help-text
      (string-append "Read a file or a highlighted Git diff without editing.\n"
        "  --ref <ref>  Compare the working tree to a Git ref (e.g. main or HEAD).\n"
        "               If unchanged, print 'No diff.' and exit without opening the reader.\n"
        "Syntax highlighting is applied when highlight supports the file type.\n"
        "Non-terminal input or output: print plain text.\n"
        "In the diff viewer: ↑/↓ switch files, j/k scroll, v view file, q/Esc quit.\n"
        "  Space or PageDown (PgDn): page down; PageUp (PgUp): page up.\n"
      ) ;string-append
    ) ;define

    ;; 参数解析结果：统一用向量表示，避免 plist 关键字冲突。
    ;;   #(help? ref file error)
    ;;   help?：-h/--help
    ;;   ref：--ref 的 Git 引用字符串，或 #f
    ;;   file：单个文件路径字符串，或 #f
    ;;   error：参数错误描述字符串，或 #f（仅在错误分支非 #f）
    (define (view-args? obj)
      (and (vector? obj) (= (vector-length obj) 4))
    ) ;define

    (define (make-view-args help? ref file error)
      (vector help? ref file error)
    ) ;define

    (define (view-args-help? a)
      (vector-ref a 0)
    ) ;define
    (define (view-args-ref a)
      (vector-ref a 1)
    ) ;define
    (define (view-args-file a)
      (vector-ref a 2)
    ) ;define
    (define (view-args-error a)
      (vector-ref a 3)
    ) ;define

    ;; args：不含 gf view / /view 前缀的字符串列表。
    ;; 与 run-view-cli 完全一致：-h/--help、--ref <ref>、单个文件，
    ;; 其余情况在 error 字段返回参数错误描述。
    (define (parse-view-args args)
      (cond
       ((or (equal? args '("-h")) (equal? args '("--help")))
        (make-view-args #t #f #f #f)
       ) ;
       ((and (pair? args) (string=? (car args) "--ref"))
        (if
          (or (not (= (length args) 2))
            (string=? (string-trim-both (cadr args)) "")
            (string-starts? (cadr args) "-")
          ) ;or
          (make-view-args #f #f #f "--ref requires a single Git reference")
          (make-view-args #f (cadr args) #f #f)
        ) ;if
       ) ;
       ((not (= (length args) 1)) (make-view-args #f #f #f "Usage:"))
       (else (make-view-args #f #f (car args) #f))
      ) ;cond
    ) ;define

    ;; 读取结果：统一用向量表示。
    ;;   #(status title make-preview text extra-args)
    ;;   status：'ok | 'no-diff | 'error
    ;;   title：阅读器标题字符串（成功时），或 #f
    ;;   make-preview：make-file-preview / make-diff-preview（成功时），或 #f
    ;;   text：原文文本（成功或 no-diff 时），或 #f
    ;;   extra-args：差异阅读器需要的 :toplevel 列表（成功时），或 '()
    (define (make-content status title make-preview text extra-args)
      (vector status title make-preview text extra-args)
    ) ;define

    (define (view-content a)
      (cond ((view-args-help? a) (make-content 'help #f #f #f '()))
            ((view-args-error a) (make-content 'error #f #f (view-args-error a) '()))
            ((view-args-ref a)
             (let-values (((text err) (read-git-diff (view-args-ref a))))
               (cond (err (make-content 'error #f #f err '()))
                     ((string=? text "") (make-content 'no-diff #f #f #f '()))
                     (else (make-content 'ok
                             (string-append "Git Diff: " (view-args-ref a))
                             make-diff-preview
                             text
                             (list :toplevel (git-toplevel))
                           ) ;make-content
                     ) ;else
               ) ;cond
             ) ;let-values
            ) ;
            (else
              (let-values (((text err) (read-view-file (view-args-file a))))
                (if text
                  (make-content 'ok (path-name (view-args-file a)) make-file-preview text '())
                  (make-content 'error #f #f err '())
                ) ;if
              ) ;let-values
            ) ;else
      ) ;cond
    ) ;define

    ;; 构造只读阅读器组件，供交互模式挂到 active-selector。
    ;; on-finish 在阅读器退出时被回调，参数为退出结果（#t 表示 Enter，
    ;; #f 表示 Esc/q/Ctrl+C），调用方据此清理 active-selector。
    (define (make-view-reader term content on-finish)
      (let* ((title (vector-ref content 1))
             (make-preview (vector-ref content 2))
             (text (vector-ref content 3))
             (extra-args (vector-ref content 4))
             (lines (string-split (string-remove-suffix text "\n") "\n"))
             (file? (eq? make-preview make-file-preview))
            ) ;
        (apply make-preview
          (append (list term title lines on-finish)
            (list :height 'full :standalone? #t)
            (if file? (list :reclaim-full? #t) '())
            extra-args
          ) ;append
        ) ;apply
      ) ;let*
    ) ;define

    ;; CLI 非交互输出：清理终端控制序列后的原文，与旧实现一致。
    (define (view-plain-text content)
      (display (sanitize-display-text (vector-ref content 3)))
    ) ;define
  ) ;begin
) ;define-library
