;; make-diff-preview
;; 将完整的统一 diff 渲染为可滚动、可翻页的只读高亮组件。
;;
;; 语法
;; ----
;; (make-diff-preview term title lines on-finish [:height mode] [:standalone? flag])
;;
;; 参数
;; ----
;; term：提供尺寸的终端；title：标题；lines：原始 diff 行列表。
;; on-finish：按 Enter 时收到 #t，Esc 或 Ctrl+C 时收到 #f。
;; height：默认 half，也可选 full 或 auto；Tab 切换高度。
;; standalone?：默认 #f；开启时使用紧凑标题和页脚，q 也可退出并回调 #f。
;;
;; 返回值
;; ----
;; 只读 TUI 组件，不修改输入，不折叠内容。高亮失败时使用清理过的纯文本。

(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (liii tui component)
  (liii tui terminal)
  (liii tui text-width)
  (gfcode view preview)
  (gfcode view theme)
) ;import
(check-set-mode! 'report-failed)

(define lines
  '("diff --git a/a b/a" "--- a/a" "+++ b/a" "@@ -1 +1 @@" "-old" "+新" ""
    "diff --git a/b b/b" "--- a/b" "+++ b/b" "@@ -1,2 +1,2 @@" " same" "-before"
    "+after")
) ;define

(let* ((term (make-virtual-terminal 80 6))
       (result 'pending)
       (comp (make-diff-preview term
               "Git Diff: main"
               lines
               (lambda (v) (set! result v))
               :height      'full
               :standalone? #t
             ) ;make-diff-preview
       ) ;comp
      ) ;
  (define (body)
    (map strip-ansi (take (cdr (component-render comp 80)) 4))
  ) ;define
  (check-true (component? comp))
  (check (body) => (take lines 4))
  (component-handle-input comp "j")
  (check (body) => (take (cdr lines) 4))
  (component-handle-input comp 'up)
  (check (body) => (take lines 4))
  (component-handle-input comp 'page-down)
  (check (body) => (take (drop lines 4) 4))
  (let ((page (component-render comp 80)))
    (check-true (string-contains? (cadr page) %fg-removed))
    (check-true (string-contains? (caddr page) %fg-added))
  ) ;let
  (component-handle-input comp 'space)
  (check (body) => (take (drop lines 8) 4))
  (component-handle-input comp #\space)
  (component-handle-input comp 'down)
  (check (body) => (drop lines 10))
  (component-handle-input comp 'page-up)
  (check (body) => (take (drop lines 6) 4))
  (component-handle-input comp 'tab)
  (check (length (component-render comp 80)) => 3)
  (check result => 'pending)
  (component-handle-input comp "q")
  (check result => #f)
) ;let*

(let* ((term (make-virtual-terminal 6 8))
       (comp (make-diff-preview term
               "\x1b;[2Jtitle"
               '("+中文\x1b;[2J0123456789" "-end")
               (lambda (v) #t)
               :height      'full
               :standalone? #t
             ) ;make-diff-preview
       ) ;comp
       (narrow (component-render comp 6))
       (body (drop-right (cdr narrow) 1))
      ) ;
  (check-true
    (every (lambda (line) (<= (display-width line) 6)) narrow)
  ) ;check-true
  (check-false (string-contains? (string-join narrow "") "\x1b;[2J"))
  (check (string-join (map strip-ansi body) "") => "+中文0123456789-end")
  (check-true (string-contains? (cadr body) %fg-added))
  (virtual-terminal-resize! term 80 8)
  (check (take (map strip-ansi (component-render comp 80)) 3)
    =>
    '(" title" "+中文0123456789" "-end")
  ) ;check
) ;let*

(for-each
  (lambda (key)
    (let* ((term (make-virtual-terminal 80 30))
           (result 'pending)
           (comp (make-diff-preview term
                   "Preview"
                   lines
                   (lambda (v) (set! result v))
                   :height 'auto
                 ) ;make-diff-preview
           ) ;comp
          ) ;
      (check
        (take (drop (map strip-ansi (component-render comp 80)) 4) (length lines))
        =>
        lines
      ) ;check
      (component-handle-input comp "q")
      (check result => 'pending)
      (component-handle-input comp key)
      (check result => (eq? key 'enter))
    ) ;let*
  ) ;lambda
  '(escape ctrl-c enter)
) ;for-each

(check-report)
