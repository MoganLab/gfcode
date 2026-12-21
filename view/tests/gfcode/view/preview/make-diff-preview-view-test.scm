;; make-diff-preview v 全文阅读
;; 验证差异阅读器按 v 查看工作区全文的行为：按文件类型自动高亮，
;; 宽度变化重新布局，切回 diff 恢复差异，二进制文件不进入全文模式。
;;
;; 语法
;; ----
;; (make-diff-preview term title lines on-finish [:height mode] [:standalone? flag] [:toplevel dir])
;;
;; 参数
;; ----
;; term 提供终端尺寸；title 是标题；lines 是原始 diff 行；on-finish 接收退出结果。
;; height 保留，默认 full；standalone? 默认 #t；toplevel 用于读取工作区文件全文。
;;
;; 返回值
;; ----
;; TUI 组件。v 全文复用 gf view 的自动高亮逻辑；二进制或已删除文件保留差异视图。

(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (liii tui component)
  (liii tui terminal)
  (liii tui text-width)
  (liii path)
  (liii tempfile)
  (liii subprocess run)
  (gfcode view preview)
  (gfcode view diff-preview)
  (gfcode view git)
  (gfcode view theme)
) ;import
(check-set-mode! 'report-failed)

(define (plain comp width)
  (map strip-ansi (component-render comp width))
) ;define

(define (plain-of str)
  (if (string? str) (strip-ansi str) str)
) ;define

;; 在 dir 仓库提交 base 文件后修改为 new 文本，返回 HEAD 差异的 diff-preview
;; 组件与终端。调用方负责 with-temp-dir 作用域。用于 v 全文模式测试。

(define (make-md-diff-comp dir file-name base new w h)
  (define (git . args)
    (check (run (cons "git" args) :cwd dir :stdin 'null :stdout 'discard) => 0)
  ) ;define
  (define (write text)
    (path-write-text (path->string (path-join dir file-name)) text)
  ) ;define
  (git "init" "-b" "main")
  (git "config" "core.autocrlf" "false")
  (git "config" "user.name" "T")
  (git "config" "user.email" "t@e.org")
  (git "config" "commit.gpgSign" "false")
  (write base)
  (git "add" file-name)
  (git "commit" "-m" "base")
  (write new)
  (let-values (((text err) (read-git-diff "HEAD" :cwd dir)))
    (check err => #f)
    (let* ((term (make-virtual-terminal w h))
           (lines (string-split (string-remove-suffix text "\n") "\n"))
           (comp (make-diff-preview term "D" lines (lambda (v) #t) :toplevel dir))
          ) ;
      (values term comp)
    ) ;let*
  ) ;let-values
) ;define

;; v 全文模式对 Markdown 高亮：标题与行内代码使用主题色。
(with-temp-dir
  (lambda (dir)
    (let-values (((term comp)
                  (make-md-diff-comp dir "doc.md"
                    "# Heading\nsome `code` here\n"
                    "# Heading\nsome `code` here\nnew line\n" 80 12
                  ) ;make-md-diff-comp
                 ) ;
                ) ;
      (component-handle-input comp "v")
      (let ((raw (component-render comp 80)))
        (check (plain-of (list-ref raw 2)) => "# Heading")
        (check-true (string-contains? (list-ref raw 2) %fg-warning))
        (check (plain-of (list-ref raw 3)) => "some `code` here")
        (check-true (string-contains? (list-ref raw 3) %fg-accent))
      ) ;let
    ) ;let-values
  ) ;lambda
) ;with-temp-dir

;; v 全文模式对非 Markdown 文件按 highlight 高亮：Python 关键字使用颜色。
(with-temp-dir
  (lambda (dir)
    (let-values (((term comp)
                  (make-md-diff-comp dir "main.py"
                    "def greet():\n    return 1\n"
                    "def greet():\n    return 2\n" 80 12
                  ) ;make-md-diff-comp
                 ) ;
                ) ;
      (component-handle-input comp "v")
      (let ((raw (component-render comp 80)))
        (check (plain-of (list-ref raw 2)) => "def greet():")
        (check-true (string-contains? (list-ref raw 2) "\x1b;["))
        (check-true (string-contains? (list-ref raw 2) "def"))
      ) ;let
    ) ;let-values
  ) ;lambda
) ;with-temp-dir

;; v 全文模式宽度变化重新布局。
(with-temp-dir
  (lambda (dir)
    (let-values (((term comp)
                  (make-md-diff-comp dir "resize.md"
                    "# T\nabcdefghijklmnopqrstuvwxyz0123456789\n"
                    "# T\nabcdefghijklmnopqrstuvwxyz0123456789extra\n" 80 12
                  ) ;make-md-diff-comp
                 ) ;
                ) ;
      (component-handle-input comp "v")
      (check-true
        (every (lambda (line) (<= (display-width line) 20)) (component-render comp 20))
      ) ;check-true
      (virtual-terminal-resize! term 16 12)
      (check-true
        (every (lambda (line) (<= (display-width line) 16)) (component-render comp 16))
      ) ;check-true
    ) ;let-values
  ) ;lambda
) ;with-temp-dir

;; v 切回 diff 后正文仍显示差异。
(with-temp-dir
  (lambda (dir)
    (let-values (((term comp)
                  (make-md-diff-comp dir "switch.md" "# Title\nold line\n"
                    "# Title\nold line\nnew line\n" 80 12
                  ) ;make-md-diff-comp
                 ) ;
                ) ;
      (component-handle-input comp "v")
      (check-true (string-contains? (car (plain comp 80)) "File:"))
      (component-handle-input comp "v")
      (check-true (string-contains? (list-ref (plain comp 80) 2) "diff --git"))
    ) ;let-values
  ) ;lambda
) ;with-temp-dir

;; v 对二进制文件不进入全文模式，保留差异视图。
(with-temp-dir
  (lambda (dir)
    (path-write-bytes (path->string (path-join dir "blob.bin"))
      (bytevector 0 1 2 0 4)
    ) ;path-write-bytes
    (let* ((term (make-virtual-terminal 80 24))
           (lines '("diff --git a/blob.bin b/blob.bin" "--- a/blob.bin"
                    "+++ b/blob.bin" "@@ -1 +1 @@" "-old" "+new")
           ) ;lines
           (comp (make-diff-preview term "D" lines (lambda (v) #t) :toplevel dir))
          ) ;
      (component-handle-input comp "v")
      (let ((p (plain comp 80)))
        (check-false (string-contains? (car p) "File:"))
        (check (list-ref p 2) => "diff --git a/blob.bin b/blob.bin")
      ) ;let
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)
