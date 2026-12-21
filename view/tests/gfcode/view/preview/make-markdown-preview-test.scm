;; make-markdown-preview
;; 将 Markdown 正文渲染为可滚动、可翻页的只读 TUI 组件。
;;
;; 语法
;; ----
;; (make-markdown-preview term title lines on-finish [:height mode] [:standalone? flag] [:cancellable? flag])
;;
;; 参数
;; ----
;; term：提供尺寸的终端；title：标题；lines：Markdown 原文行列表。
;; on-finish：按 Enter 收到 #t；cancellable? 为 #t（默认）时 Esc 或 Ctrl+C 收到 #f，
;; 为 #f 时取消键被忽略、只能 Enter 继续。
;; height：默认 half，也可选 full 或按折行后的高度决定的 auto；Tab 手动切换。
;; standalone?：默认 #f；开启时使用紧凑的标题和页脚，表格随宽度折行，q 也可退出（仅可取消时）。
;; cancellable?：默认 #t；为 #f 时隐藏取消按键提示并忽略 Esc、Ctrl+C 与 q。
;;
;; 返回值
;; ----
;; TUI 组件。Markdown 解析失败时安全回退为纯文本。缓存按宽度更新，滚动停在末页。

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

(define (plain comp width)
  (map strip-ansi (component-render comp width))
) ;define

(let* ((term (make-virtual-terminal 80 6))
       (result 'pending)
       (comp (make-markdown-preview term
               "test.md"
               '("# Header" "" "" "one" "two" "three" "four")
               (lambda (v) (set! result v))
               :height      'full
               :standalone? #t
             ) ;make-markdown-preview
       ) ;comp
      ) ;
  (check-true (component? comp))
  (check-true (string-contains? (cadr (component-render comp 80)) %fg-warning))
  (check (take (plain comp 80) 5) => '(" test.md" "# Header" "" "" "one"))
  (component-handle-input comp #\j)
  (check (list-ref (plain comp 80) 4) => "two")
  (component-handle-input comp 'space)
  (component-handle-input comp 'down)
  (check (take (cdr (plain comp 80)) 4) => '("one" "two" "three" "four"))
  (virtual-terminal-resize! term 80 8)
  (check (take (cdr (plain comp 80)) 6) => '("" "" "one" "two" "three" "four"))
  (component-handle-input comp 'page-up)
  (check (cadr (plain comp 80)) => "# Header")
  (component-handle-input comp 'tab)
  (check (length (plain comp 80)) => 4)
  (check result => 'pending)
  (component-handle-input comp "q")
  (check result => #f)
) ;let*

(let* ((term (make-virtual-terminal 80 30))
       (result 'pending)
       (comp (make-markdown-preview term
               "Notes"
               (make-list 4 "abcdefghijklmnop")
               (lambda (v) (set! result v))
               :height 'auto
             ) ;make-markdown-preview
       ) ;comp
      ) ;
  (check (take (drop (plain comp 80) 4) 4) => (make-list 4 "abcdefghijklmnop"))
  (virtual-terminal-resize! term 8 30)
  (check (take (drop (plain comp 8) 4) 8)
    =>
    '("abcdefgh" "ijklmnop" "abcdefgh" "ijklmnop" "abcdefgh" "ijklmnop"
      "abcdefgh" "ijklmnop")
  ) ;check
  (component-handle-input comp "q")
  (check result => 'pending)
  (component-handle-input comp 'enter)
  (check result => #t)
) ;let*

(let* ((term (make-virtual-terminal 12 20))
       (comp (make-markdown-preview term
               "table.md"
               '("a|b" "---|---" "longword|last")
               (lambda (v) #t)
               :height      'full
               :standalone? #t
             ) ;make-markdown-preview
       ) ;comp
       (lines (plain comp 12))
      ) ;
  (check-true
    (every (lambda (line) (<= (display-width line) 12)) lines)
  ) ;check-true
  (check-true (string-contains? (string-join lines "") "last"))
) ;let*

(let* ((term (make-virtual-terminal 50 10))
       (comp (make-markdown-preview term
               "fallback"
               '("# Title\n\x1b;[2Jstill readable")
               (lambda (v) #t)
               :height      'full
               :standalone? #t
             ) ;make-markdown-preview
       ) ;comp
      ) ;
  (check (take (cdr (component-render comp 50)) 2)
    =>
    '("# Title" "still readable")
  ) ;check
) ;let*

;; cancellable? 为 #f：嵌入预览页脚不显示 Esc back，Esc 与 Ctrl+C 被忽略，Enter 继续
(let* ((term (make-virtual-terminal 60 20))
       (result 'pending)
       (body (map (lambda (n) (format #f "Line ~D" n)) (iota 30 1)))
       (comp (make-markdown-preview term
               "plan.md"
               body
               (lambda (v) (set! result v))
               :cancellable? #f
             ) ;make-markdown-preview
       ) ;comp
      ) ;
  (let ((rendered (component-render comp 60)))
    (check-false (any (lambda (l) (string-contains? l "Esc back")) rendered))
    (check-true (any (lambda (l) (string-contains? l "Enter continue")) rendered))
  ) ;let
  (component-handle-input comp 'escape)
  (check result => 'pending)
  (component-handle-input comp 'ctrl-c)
  (check result => 'pending)
  (component-handle-input comp 'enter)
  (check result => #t)
) ;let*

;; cancellable? 为 #f 且 standalone?：页脚不含 q/Esc quit，q 也被忽略
(let* ((term (make-virtual-terminal 60 12))
       (result 'pending)
       (comp (make-markdown-preview term
               "test.md"
               '("one" "two" "three")
               (lambda (v) (set! result v))
               :height       'full
               :standalone?  #t
               :cancellable? #f
             ) ;make-markdown-preview
       ) ;comp
      ) ;
  (let ((rendered (component-render comp 60)))
    (check-false (any (lambda (l) (string-contains? l "q/Esc quit")) rendered))
  ) ;let
  (component-handle-input comp "q")
  (check result => 'pending)
  (component-handle-input comp 'escape)
  (check result => 'pending)
  (component-handle-input comp 'enter)
  (check result => #t)
) ;let*

(check-report)
