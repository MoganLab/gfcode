;; make-diff-preview
;; 将统一 diff 渲染为分区只读组件：上方显示选中文件的 diff，下方固定最多 5
;; 行文件列表（带全局编号）和总统计。方向键切换文件，j/k 滚动正文，空格或
;; PgDn 向下翻页，PgUp 向上翻页，翻页停在当前文件的首尾。v 查看选中文件
;; 的工作区全文，按文件类型自动高亮（Markdown 专用渲染、其余走 highlight
;; 语法高亮或纯文本回退），与 gf view <文件> 显示一致，并随终端宽度重新折行；
;; 解析失败回退纯文本。二进制或已删除文件不进入全文模式。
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
;; 组件携带 read-only-preview 与固定全屏的 preview-mode 槽，全屏时回收应用页脚。

(import (scheme base)
  (liii check)
  (liii string)
  (only (liii tui component) component? component-render component-handle-input)
  (only (liii tui terminal) make-virtual-terminal virtual-terminal-resize!)
  (only (liii tui text-width) strip-ansi)
  (only (liii path) path path-join path->string path-write-text path-name)
  (liii tempfile)
  (liii subprocess run)
  (gfcode view diff-preview)
  (gfcode view preview)
  (gfcode view theme)
) ;import
(check-set-mode! 'report-failed)

(define (plain comp width)
  (map strip-ansi (component-render comp width))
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
  ;; 声明只读预览标记与固定全屏的 preview-mode 槽，供整帧渲染隐藏应用页脚
  (check-true (read-only-preview? comp))
  (check-true (preview-fullscreen? comp 80))
  (check-true (string-contains? (car page) "1/2"))
  (check-true (string-contains? (car page) "Git Diff: main"))
  (check-true (string-contains? (car page) "a"))
  (check (list-ref page 2) => "diff --git a/a b/a")
  (check result => 'pending)
  (component-handle-input comp "q")
  (check result => #f)
) ;let*

(let* ((term2 (make-virtual-terminal 80 12))
       (comp2 (make-diff-preview term2 "Git Diff: main" diff-lines (lambda (v) #t)))
      ) ;
  (component-handle-input comp2 "j")
  (let ((q1 (plain comp2 80)))
    (check (list-ref q1 2) => "--- a/a")
  ) ;let
  (component-handle-input comp2 'down)
  (let ((q2 (plain comp2 80)))
    (check (list-ref q2 2) => "diff --git a/b b/b")
  ) ;let
) ;let*

(check-report)
