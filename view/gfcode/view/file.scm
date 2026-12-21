;; Copyright (C) 2026 The Goldfish Scheme Authors. MIT License.
(define-library (gfcode view file)
  (export read-view-file view-file-readable? view-file-binary?
    markdown-filename? definition-for-file highlight-file-layout
  ) ;export
  (import (scheme base)
    (only (liii list) append-map)
    (only (liii string) string-ends? string-remove-suffix string-split)
    (only (liii path) path-file? path-read-text path-read-bytes)
    (only (liii tui text-width) wrap-text)
    (only (liii pi code utils shell) sanitize-display-text)
    (only (liii highlight definition) load-definition-for-file)
    (only (liii highlight highlighter) initial-highlight-state)
    (only (liii highlight tui-render) highlight-line-to-ansi)
    (only (liii highlight theme) default-breeze-dark-theme)
  ) ;import
  (begin
    ;; 统计前 sample 字节内是否出现 NUL 字节。NUL 是最可靠的二进制标志；
    ;; 其余 C0 控制字符（含 ESC、DEL）由 sanitize-display-text 清理，
    ;; 不据此拒绝阅读。超过 sample 上限后停止扫描，避免大文件全量读入。
    (define (binary-bytes? bv len sample)
      (let loop
        ((i 0) (n 0))
        (if (or (>= i len) (>= n sample))
          #f
          (if (= (bytevector-u8-ref bv i) 0) #t (loop (+ i 1) (+ n 1)))
        ) ;if
      ) ;let
    ) ;define

    ;; 判断文件是否为二进制文件：扫描前若干字节，命中 NUL 即视为二进制。
    (define (view-file-binary? path)
      (let ((bv (path-read-bytes path)))
        (binary-bytes? bv (bytevector-length bv) 8192)
      ) ;let
    ) ;define

    ;; 判断路径是否可读的普通文件。
    (define (view-file-readable? path)
      (and (path-file? path) (not (view-file-binary? path)))
    ) ;define

    ;; 统一文件读取：目录、不存在、二进制均失败，返回 (values text #f)。
    ;; 成功时 text 已清理终端控制序列；失败时 text 为 #f，err 为描述字符串。
    (define (read-view-file path)
      (cond
       ((not (path-file? path))
        (values #f (string-append "cannot read file: " (sanitize-display-text path)))
       ) ;
       ((view-file-binary? path)
        (values #f
          (string-append "binary file not supported: " (sanitize-display-text path))
        ) ;values
       ) ;
       (else
         (guard
           (e
            ((file-error? e)
             (values #f (string-append "cannot read file: " (sanitize-display-text path)))
            ) ;
            (else (values #f "read error"))
           ) ;e
           (let ((text (path-read-text path)))
             (values (sanitize-display-text text) #f)
           ) ;let
         ) ;guard
       ) ;else
      ) ;cond
    ) ;define

    ;; Markdown 文件名识别：与 highlight markdown 语法定义的扩展名一致
    ;; （*.md、*.markdown、*.mmd），大小写不敏感。
    (define (markdown-filename? filename)
      (or (string-ends? filename ".md")
        (string-ends? filename ".markdown")
        (string-ends? filename ".mmd")
        (string-ends? filename ".MD")
        (string-ends? filename ".MARKDOWN")
        (string-ends? filename ".MMD")
      ) ;or
    ) ;define

    ;; 根据 filename 自动匹配 highlight 语法定义。Markdown 由专用渲染器处理，
    ;; 不走 highlight；无匹配定义时返回 #f，调用方回退纯文本。
    (define (definition-for-file filename)
      (and (not (markdown-filename? filename))
        (catch #t (lambda () (load-definition-for-file filename)) (lambda args #f))
      ) ;and
    ) ;define

    ;; 按 width 折行的高亮渲染辅助。
    (define (wrapped-layout lines)
      (lambda (width) (append-map (lambda (line) (wrap-text line width)) lines))
    ) ;define

    ;; 用 highlight 将整段行高亮为 ANSI 字符串列表（逐行传递状态），
    ;; 再交给 wrapped-layout 按终端宽度折行。失败时回退纯文本。
    (define (highlight-file-layout lines def theme)
      (if (not def)
        (wrapped-layout (map sanitize-display-text lines))
        (catch #t
          (lambda ()
            (let loop
              ((rest lines) (state (initial-highlight-state def)) (out '()))
              (if (null? rest)
                (wrapped-layout (reverse out))
                (let ((line (sanitize-display-text (car rest))))
                  (let-values (((rendered next) (highlight-line-to-ansi line state def theme)))
                    (loop (cdr rest) next (cons rendered out))
                  ) ;let-values
                ) ;let
              ) ;if
            ) ;let
          ) ;lambda
          (lambda args (wrapped-layout (map sanitize-display-text lines)))
        ) ;catch
      ) ;if
    ) ;define
  ) ;begin
) ;define-library
