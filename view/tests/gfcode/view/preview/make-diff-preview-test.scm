;; make-diff-preview
;; 将统一 diff 渲染为分区只读组件：上方显示选中文件的 diff，下方固定最多 5
;; 行文件列表（带全局编号）和总统计。方向键切换文件，j/k 滚动正文，空格或
;; PgDn 向下翻页，PgUp 向上翻页，翻页停在当前文件的首尾。v 查看选中 .md 文件
;; 的工作区全文，复用 Markdown 高亮与表格布局，与 gf view 文件.md 显示一致，
;; 并随终端宽度重新折行；解析失败回退纯文本。
;;
;; 语法
;; ----
;; (make-diff-preview term title lines on-finish [:height mode] [:standalone? flag] [:toplevel dir])
;;
;; 参数
;; ----
;; term：提供尺寸的终端；title：标题；lines：原始 diff 行列表。
;; on-finish：按 Enter 收到 #t，Esc 或 Ctrl+C 收到 #f。
;; height：保留参数，默认 full。
;; standalone?：默认 #t；q 也可退出并回调 #f。
;; toplevel：仓库根目录，传入时 v 才能读取工作区文件全文。
;;
;; 返回值
;; ----
;; TUI 组件。正文独占文件列表和统计之外的全部空间。列表最多 5 行并自动跟随滚动。

(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (liii tui component)
  (liii tui terminal)
  (liii tui text-width)
  (only (liii unicode) utf8-make-string)
  (liii path)
  (liii tempfile)
  (liii subprocess run)
  (gfcode view preview)
  (gfcode view diff-list)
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

(define (border-line w)
  (string-append %fg-border (utf8-make-string w #\─) %ansi-reset)
) ;define

(define (tail-n lst n)
  (list-tail lst (- (length lst) n))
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

(define diff-lines
  '("diff --git a/a b/a" "--- a/a" "+++ b/a" "@@ -1 +1 @@" "-old" "+新" ""
    "diff --git a/b b/b" "--- a/b" "+++ b/b" "@@ -1,2 +1,2 @@" " same" "-before"
    "+after")
) ;define

(let* ((term (make-virtual-terminal 80 30))
       (result 'pending)
       (comp (make-diff-preview term
               "Git Diff: main"
               diff-lines
               (lambda (v) (set! result v))
             ) ;make-diff-preview
       ) ;comp
       (page (plain comp 80))
      ) ;
  (check-true (component? comp))
  (check-true (string-contains? (car page) "1/2"))
  (check-true (string-contains? (car page) "Git Diff: main"))
  (check-true (string-contains? (car page) "a"))
  (check (list-ref page 2) => "diff --git a/a b/a")
  (let ((rows (tail-n page 3)))
    (check-true (string-contains? (car rows) "❯"))
    (check-true (string-contains? (car rows) "1"))
    (check-true (string-contains? (cadr rows) "2"))
    (check-false (string-contains? (cadr rows) "❯"))
    (check-true (string-contains? (list-ref rows 2) "2 files changed"))
    (check-true (string-contains? (list-ref rows 2) "2 insertions"))
    (check-true (string-contains? (list-ref rows 2) "2 deletions"))
  ) ;let
  (let* ((term2 (make-virtual-terminal 80 12))
         (comp2 (make-diff-preview term2 "Git Diff: main" diff-lines (lambda (v) #t)))
         (q0 (plain comp2 80))
        ) ;
    (check (list-ref q0 2) => "diff --git a/a b/a")
    (component-handle-input comp2 "j")
    (let ((q1 (plain comp2 80)))
      (check (list-ref q1 2) => "--- a/a")
    ) ;let
  ) ;let*
  (let ((p2 (plain comp 80)))
    (check-true
      (string-contains? (list-ref p2 (- (length p2) 1)) "2 files changed")
    ) ;check-true
  ) ;let
  (component-handle-input comp 'down)
  (let ((p3 (plain comp 80)))
    (check-true (string-contains? (car p3) "2/2"))
    (check (list-ref p3 2) => "diff --git a/b b/b")
    (let ((rows (tail-n p3 3)))
      (check-false (string-contains? (car rows) "❯"))
      (check-true (string-contains? (cadr rows) "❯"))
    ) ;let
  ) ;let
  (component-handle-input comp 'up)
  (let ((p4 (plain comp 80)))
    (check-true (string-contains? (car p4) "1/2"))
    (check (list-ref p4 2) => "diff --git a/a b/a")
  ) ;let
  (check result => 'pending)
  (component-handle-input comp "q")
  (check result => #f)
) ;let*

(with-temp-dir
  (lambda (dir)
    (define (git . args)
      (check (run (cons "git" args) :cwd dir :stdin 'null :stdout 'discard) => 0)
    ) ;define
    (define (write name text)
      (path-write-text (path->string (path-join dir name)) text)
    ) ;define
    (git "init" "-b" "main")
    (git "config" "core.autocrlf" "false")
    (git "config" "user.name" "T")
    (git "config" "user.email" "t@e.org")
    (git "config" "commit.gpgSign" "false")
    (write "notes.md" "# Title\nold line\n")
    (git "add" "notes.md")
    (git "commit" "-m" "base")
    (write "notes.md" "# Title\nold line\nnew line\n")
    (let-values (((text err) (read-git-diff "HEAD" :cwd dir)))
      (check err => #f)
      (check-true (string-contains? text "+new line"))
      (let* ((term (make-virtual-terminal 80 7))
             (result 'pending)
             (lines (string-split (string-remove-suffix text "\n") "\n"))
             (comp (make-diff-preview term
                     "Git Diff: HEAD"
                     lines
                     (lambda (v) (set! result v))
                     :toplevel dir
                   ) ;make-diff-preview
             ) ;comp
             (p1 (plain comp 80))
            ) ;
        (check-true (string-contains? (car p1) "notes.md"))
        (component-handle-input comp "v")
        (let ((p2 (plain comp 80)))
          (check-true (string-contains? (car p2) "File:"))
          (check-true (string-contains? (car p2) "notes.md"))
          (check (list-ref p2 2) => "# Title")
        ) ;let
        (component-handle-input comp "j")
        (let ((p3 (plain comp 80)))
          (check (list-ref p3 2) => "old line")
        ) ;let
        (component-handle-input comp "v")
        (let ((p4 (plain comp 80)))
          (check-true (string-contains? (list-ref p4 2) "diff --git"))
        ) ;let
        (component-handle-input comp "q")
        (check result => #f)
      ) ;let*
    ) ;let-values
  ) ;lambda
) ;with-temp-dir

(define (make-n-file-diff n)
  (let loop
    ((i 0) (acc '()))
    (if (= i n)
      acc
      (let* ((f (string-append "f" (number->string i)))
             (block (list (string-append "diff --git a/" f " b/" f)
                      (string-append "--- a/" f)
                      (string-append "+++ b/" f)
                      "@@ -1 +1 @@"
                      "-x"
                      "+y"
                    ) ;list
             ) ;block
            ) ;
        (loop (+ i 1) (append acc block))
      ) ;let*
    ) ;if
  ) ;let
) ;define

(let* ((term (make-virtual-terminal 80 30))
       (result 'pending)
       (comp (make-diff-preview term "D" (make-n-file-diff 8) (lambda (v) (set! result v)))
       ) ;comp
      ) ;
  (let ((p (plain comp 80)))
    (check (length (tail-n p 1)) => 1)
    (check-true (string-contains? (list-ref (tail-n p 6) 0) "❯"))
    (check-true (string-contains? (list-ref (tail-n p 6) 0) "f0"))
  ) ;let
  (for-each (lambda (_) (component-handle-input comp 'down)) (list 1 2 3 4 5))
  (let* ((p (plain comp 80)) (rows (tail-n p 6)))
    (check-true (string-contains? (list-ref rows 2) "❯"))
    (check-true (string-contains? (list-ref rows 2) "f5"))
    (check (length (take rows 5)) => 5)
  ) ;let*
  (component-handle-input comp "q")
  (check result => #f)
) ;let*

(let* ((term (make-virtual-terminal 80 24))
       (result 'pending)
       (comp (make-diff-preview term
               "D"
               '("diff --git a/only.md b/only.md" "--- a/only.md"
                 "+++ b/only.md" "@@ -1 +1 @@" "-a" "+b")
               (lambda (v) (set! result v))
             ) ;make-diff-preview
       ) ;comp
       (p (plain comp 80))
      ) ;
  (check-true (string-contains? (car p) "only.md"))
  (check-true (string-contains? (car p) "1/1"))
  (let ((rows (tail-n p 2)))
    (check-true (string-contains? (car rows) "❯"))
    (check-true (string-contains? (cadr rows) "1 file changed"))
  ) ;let
  (component-handle-input comp "q")
  (check result => #f)
) ;let*

(let* ((term (make-virtual-terminal 80 24))
       (comp (make-diff-preview term "D" diff-lines (lambda (v) #t)))
      ) ;
  (component-render comp 80)
  (virtual-terminal-resize! term 60 16)
  (let ((p (plain comp 60)))
    (check-true (<= (display-width (car p)) 60))
    (check-true (string-contains? (car p) "1/2"))
    (check-true
      (string-contains? (list-ref p (- (length p) 1)) "2 files changed")
    ) ;check-true
  ) ;let
  (virtual-terminal-resize! term 40 40)
  (let ((p (plain comp 40)))
    (check-true (<= (display-width (car p)) 40))
    (check (list-ref p 2) => "diff --git a/a b/a")
  ) ;let
) ;let*

(with-temp-dir
  (lambda (dir)
    (path-write-text (path->string (path-join dir "code.scm")) "(a)\n(b)\n")
    (let* ((term (make-virtual-terminal 80 24))
           (lines '("diff --git a/code.scm b/code.scm" "--- a/code.scm"
                    "+++ b/code.scm" "@@ -1 +1 @@" "-(a)" "+(c)")
           ) ;lines
           (comp (make-diff-preview term "D" lines (lambda (v) #t) :toplevel dir))
          ) ;
      (component-handle-input comp "v")
      (let ((p (plain comp 80)))
        (check-false (string-contains? (car p) "File:"))
        (check (list-ref p 2) => "diff --git a/code.scm b/code.scm")
      ) ;let
    ) ;let*
  ) ;lambda
) ;with-temp-dir

;; 底部固定布局：渲染总行数等于终端高度，统计行总在最后一行，
;; 文件列表紧贴统计行上方，正文不足时用空行补齐。
(let* ((term (make-virtual-terminal 80 24))
       (comp (make-diff-preview term
               "D"
               '("diff --git a/one.md b/one.md" "--- a/one.md" "+++ b/one.md"
                 "@@ -1 +1 @@" "-a" "+b")
               (lambda (v) #t)
             ) ;make-diff-preview
       ) ;comp
       (p (plain comp 80))
      ) ;
  (check (length p) => 24)
  (check (list-ref p 23) => (plain-of (summary-line (list (list 1 1 #f)) 80)))
  (check-true (string-contains? (list-ref p 23) "1 file changed"))
  (check (list-ref p 22) => (plain-of (file-row 1 "one.md" (list 1 1 #f) 80 #t)))
  (check-true (string-contains? (list-ref p 22) "❯"))
  (check (list-ref p 21) => (plain-of (border-line 80)))
) ;let*

;; 多文件：列表按实际文件数占行，不足 5 行不预留多余空行。
(let* ((term (make-virtual-terminal 80 24))
       (comp (make-diff-preview term "D" diff-lines (lambda (v) #t)))
       (p (plain comp 80))
      ) ;
  (check (length p) => 24)
  (check (list-ref p 23)
    =>
    (plain-of (summary-line (list (list 1 1 #f) (list 1 1 #f)) 80))
  ) ;check
  (check-true (string-contains? (list-ref p 23) "2 files changed"))
  (check-true (string-contains? (list-ref p 21) "❯"))
  (check-true (string-contains? (list-ref p 22) "2"))
  (check (list-ref p 20) => (plain-of (border-line 80)))
) ;let*

;; 超过 5 个文件：列表窗口封顶 5 行，统计仍位于最后一行。
(let* ((term (make-virtual-terminal 80 30))
       (comp (make-diff-preview term "D" (make-n-file-diff 8) (lambda (v) #t)))
       (p (plain comp 80))
      ) ;
  (check (length p) => 30)
  (check (list-ref p 29)
    =>
    (plain-of (summary-line (make-list 8 (list 1 1 #f)) 80))
  ) ;check
  (check-true (string-contains? (list-ref p 29) "8 files changed"))
  (check (length (tail-n p 6)) => 6)
) ;let*

;; 切换文件后底部布局保持稳定。
(let* ((term (make-virtual-terminal 80 24))
       (comp (make-diff-preview term "D" diff-lines (lambda (v) #t)))
      ) ;
  (let ((p0 (plain comp 80)))
    (check (length p0) => 24)
  ) ;let
  (component-handle-input comp 'down)
  (let ((p1 (plain comp 80)))
    (check (length p1) => 24)
    (check (list-ref p1 23)
      =>
      (plain-of (summary-line (list (list 1 1 #f) (list 1 1 #f)) 80))
    ) ;check
    (check-true (string-contains? (list-ref p1 22) "❯"))
  ) ;let
) ;let*

;; 调整终端大小后重新渲染，统计行仍位于最后一行。
(let* ((term (make-virtual-terminal 80 24))
       (comp (make-diff-preview term "D" diff-lines (lambda (v) #t)))
      ) ;
  (component-render comp 80)
  (virtual-terminal-resize! term 60 16)
  (let ((p (plain comp 60)))
    (check (length p) => 16)
    (check (list-ref p 15)
      =>
      (plain-of (summary-line (list (list 1 1 #f) (list 1 1 #f)) 60))
    ) ;check
    (check-true (string-contains? (list-ref p 15) "2 files changed"))
  ) ;let
) ;let*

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

(check-report)
