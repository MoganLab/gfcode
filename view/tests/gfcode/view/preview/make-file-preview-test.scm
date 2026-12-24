;; make-file-preview
;; 根据 filename 自动选择 Markdown 专用渲染、highlight 语法高亮或纯文本回退的
;; 只读 TUI 组件，复用 make-read-only-preview 的滚动与翻页。
;;
;; 语法
;; ----
;; (make-file-preview term filename lines on-finish [:height mode] [:standalone? flag] [:cancellable? flag] [:reclaim-full? flag])
;;
;; 参数
;; ----
;; term：提供尺寸的终端；filename：文件名（用于匹配语法）；lines：原文行列表。
;; on-finish：按 Enter 收到 #t；cancellable? 为 #t（默认）时 Esc 或 Ctrl+C 收到 #f。
;; height：默认 full；standalone?：默认 #t，q 也可退出（仅可取消时）。
;; cancellable?：默认 #t；为 #f 时忽略 Esc、Ctrl+C 与 q。
;; reclaim-full?：默认 #f；为 #t 时全屏模式回收应用页脚，供整帧渲染隐藏应用页脚。
;;
;; 返回值
;; ----
;; TUI 组件。Markdown 文件复用 Markdown 渲染器；其余文件按 highlight
;; 语法定义自动高亮；无匹配定义或高亮失败时回退纯文本。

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

;; Scheme 文件按 highlight 高亮：define 标识符使用主题色。
(let* ((term (make-virtual-terminal 80 6))
       (comp (make-file-preview term
               "code.scm"
               '("(define (add a b)" "  (+ a b))")
               (lambda (v) #t)
             ) ;make-file-preview
       ) ;comp
       (raw (component-render comp 80))
      ) ;
  (check-true (component? comp))
  (check (list-ref (plain comp 80) 1) => "(define (add a b)")
  (check-true (string-contains? (list-ref raw 1) "\x1b;["))
  (check-true (string-contains? (list-ref raw 1) "define"))
) ;let*

;; Python 文件高亮：关键字 def 使用颜色。
(let* ((term (make-virtual-terminal 80 6))
       (comp (make-file-preview term
               "main.py"
               '("def greet(name):" "    print(name)")
               (lambda (v) #t)
             ) ;make-file-preview
       ) ;comp
       (raw (component-render comp 80))
      ) ;
  (check (list-ref (plain comp 80) 1) => "def greet(name):")
  (check-true (string-contains? (list-ref raw 1) "\x1b;["))
  (check-true (string-contains? (list-ref raw 1) "def"))
) ;let*

;; JSON 文件高亮：键名与数字使用颜色。
(let* ((term (make-virtual-terminal 80 6))
       (comp (make-file-preview term
               "data.json"
               '("{\"key\": [1, 2.5, true]}")
               (lambda (v) #t)
             ) ;make-file-preview
       ) ;comp
       (raw (component-render comp 80))
      ) ;
  (check (list-ref (plain comp 80) 1) => "{\"key\": [1, 2.5, true]}")
  (check-true (string-contains? (list-ref raw 1) "\x1b;["))
) ;let*

;; 特殊文件名 CMakeLists.txt 识别为 CMake 高亮。
(let* ((term (make-virtual-terminal 80 6))
       (comp (make-file-preview term
               "CMakeLists.txt"
               '("cmake_minimum_required(VERSION 3.10)" "project(Foo)")
               (lambda (v) #t)
             ) ;make-file-preview
       ) ;comp
       (raw (component-render comp 80))
      ) ;
  (check (list-ref (plain comp 80) 1) => "cmake_minimum_required(VERSION 3.10)")
  (check-true (string-contains? (list-ref raw 1) "\x1b;["))
) ;let*

;; .bashrc 识别为 Bash 高亮。
(let* ((term (make-virtual-terminal 80 6))
       (comp (make-file-preview term
               ".bashrc"
               '("export PATH=$HOME/bin:$PATH" "alias ll='ls -l'")
               (lambda (v) #t)
             ) ;make-file-preview
       ) ;comp
       (raw (component-render comp 80))
      ) ;
  (check (list-ref (plain comp 80) 1) => "export PATH=$HOME/bin:$PATH")
  (check-true (string-contains? (list-ref raw 1) "\x1b;["))
) ;let*

;; 未知扩展名回退纯文本，无 ANSI 颜色码。
(let* ((term (make-virtual-terminal 80 6))
       (comp (make-file-preview term
               "notes.xyz123"
               '("just plain text" "no highlight")
               (lambda (v) #t)
             ) ;make-file-preview
       ) ;comp
       (raw (component-render comp 80))
      ) ;
  (check (list-ref (plain comp 80) 1) => "just plain text")
  (check-false (string-contains? (list-ref raw 1) "\x1b;["))
) ;let*

;; 无扩展名文件回退纯文本。
(let* ((term (make-virtual-terminal 80 6))
       (comp (make-file-preview term
               "LICENSE"
               '("The MIT License" "Copyright (c) example")
               (lambda (v) #t)
             ) ;make-file-preview
       ) ;comp
       (raw (component-render comp 80))
      ) ;
  (check (list-ref (plain comp 80) 1) => "The MIT License")
  (check-false (string-contains? (list-ref raw 1) "\x1b;["))
) ;let*

;; Markdown 文件复用 Markdown 渲染器：标题使用主题色。
(let* ((term (make-virtual-terminal 80 6))
       (comp (make-file-preview term
               "doc.md"
               '("# Heading" "some `code` here")
               (lambda (v) #t)
             ) ;make-file-preview
       ) ;comp
       (raw (component-render comp 80))
      ) ;
  (check (list-ref (plain comp 80) 1) => "# Heading")
  (check-true (string-contains? (list-ref raw 1) %fg-warning))
  (check (list-ref (plain comp 80) 2) => "some `code` here")
  (check-true (string-contains? (list-ref raw 2) %fg-accent))
) ;let*

;; Markdown 大写扩展名也复用 Markdown 渲染器。
(let* ((term (make-virtual-terminal 80 6))
       (comp (make-file-preview term "README.MD" '("# Title" "body") (lambda (v) #t)))
       (raw (component-render comp 80))
      ) ;
  (check-true (string-contains? (list-ref raw 1) %fg-warning))
) ;let*

;; 多行字符串高亮状态跨行延续：第一行未闭合字符串，第二行仍在字符串中。
(let* ((term (make-virtual-terminal 80 6))
       (comp (make-file-preview term
               "str.py"
               '("x = \"unterminated" "still in string\"")
               (lambda (v) #t)
             ) ;make-file-preview
       ) ;comp
       (raw (component-render comp 80))
      ) ;
  (check-true (string-contains? (list-ref raw 1) "\x1b;["))
  (check-true (string-contains? (list-ref raw 2) "\x1b;["))
) ;let*

;; 终端宽度变化重新折行，不重复高亮。
(let* ((term (make-virtual-terminal 80 6))
       (comp (make-file-preview term
               "wrap.scm"
               '("(define (long-name arg1 arg2) (+ arg1 arg2))")
               (lambda (v) #t)
             ) ;make-file-preview
       ) ;comp
      ) ;
  (check-true
    (every (lambda (line) (<= (display-width line) 20)) (component-render comp 20))
  ) ;check-true
  (virtual-terminal-resize! term 16 6)
  (check-true
    (every (lambda (line) (<= (display-width line) 16)) (component-render comp 16))
  ) ;check-true
) ;let*

;; 交互：j/k 滚动、q 退出。
(let* ((term (make-virtual-terminal 80 4))
       (result 'pending)
       (comp (make-file-preview term
               "scroll.scm"
               '("one" "two" "three" "four" "five")
               (lambda (v) (set! result v))
             ) ;make-file-preview
       ) ;comp
      ) ;
  (component-handle-input comp "j")
  (check (list-ref (plain comp 80) 1) => "two")
  (component-handle-input comp "k")
  (check (list-ref (plain comp 80) 1) => "one")
  (check result => 'pending)
  (component-handle-input comp "q")
  (check result => #f)
) ;let*

;; 终端自带的 ANSI 控制序列在阅读前被清理。
(let* ((term (make-virtual-terminal 80 6))
       (comp (make-file-preview term
               "dirty.scm"
               '("(define x 1)\x1b;[2J" "after")
               (lambda (v) #t)
             ) ;make-file-preview
       ) ;comp
       (raw (component-render comp 80))
      ) ;
  (check (list-ref (plain comp 80) 1) => "(define x 1)")
  (check-false (string-contains? (list-ref raw 1) "\x1b;[2J"))
) ;let*

;; reclaim-full? 默认 #f：不声明全屏回收，preview-fullscreen? 返回 #f。
;; 为 #t 时声明 preview-mode 槽，全屏时 preview-fullscreen? 返回 #t，
;; 半屏（Tab 切换）后返回 #f。
(let* ((term (make-virtual-terminal 80 24))
       (lines (map (lambda (n) (format #f "Line ~D" n)) (iota 40 1)))
       (default (make-file-preview term "plan.md" lines (lambda (v) #t)))
       (reclaim (make-file-preview term "plan.md" lines (lambda (v) #t) :reclaim-full? #t)
       ) ;reclaim
      ) ;
  (check-false (preview-fullscreen? default 80))
  (check-true (preview-fullscreen? reclaim 80))
  (component-handle-input reclaim 'tab)
  (check-false (preview-fullscreen? reclaim 80))
  (component-handle-input reclaim 'tab)
  (check-true (preview-fullscreen? reclaim 80))
) ;let*

(check-report)
