;; make-view-reader
;; 用加载结果构造只读阅读器组件，供交互模式挂到 active-selector。
;;
;; 语法
;; ----
;; (make-view-reader term content on-finish)
;;
;; 参数
;; ----
;; term : terminal?
;; 终端实例。
;; content : vector?
;; view-content 返回的 'ok 内容向量。
;; on-finish : procedure?
;; 阅读器退出回调，参数为退出结果（#t Enter，#f Esc/q/Ctrl+C）。
;;
;; 返回值
;; ----
;; component? 只读阅读器组件，退出时回调 on-finish。
;; 文件阅读器全屏时回收应用页脚，Tab 可切换半屏；差异阅读器始终全屏。
;; 两者均声明 read-only-preview 与 preview-mode 槽，供整帧渲染隐藏应用页脚。

(import (scheme base)
  (liii check)
  (liii list)
  (only (liii os) getcwd chdir)
  (liii path)
  (liii string)
  (liii subprocess run)
  (liii tempfile)
  (liii tui)
  (liii tui component)
  (gfcode view reader)
  (gfcode view preview)
) ;import
(check-set-mode! 'report-failed)

;; 文件阅读器：Esc 触发 on-finish #f，渲染包含标题与正文
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "code.py")))
           (parsed (parse-view-args (list f)))
           (term (make-virtual-terminal 80 6))
          ) ;
      (path-write-text f "def greet():\n    return 1\n")
      (let* ((finished #f)
             (reader (make-view-reader term
                       (view-content parsed)
                       (lambda (result) (set! finished result))
                     ) ;make-view-reader
             ) ;reader
            ) ;
        (check-true (component? reader))
        (component-handle-input reader 'escape)
        (check finished => #f)
        ;; q 也退出
        (set! finished 'pending)
        (component-handle-input reader "q")
        (check finished => #f)
      ) ;let*
    ) ;let*
  ) ;lambda
) ;with-temp-dir

;; 文件阅读器声明预览元数据与全屏状态：全屏回收页脚，Tab 切换半屏
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "plan.md")))
           (parsed (parse-view-args (list f)))
           (term (make-virtual-terminal 80 24))
           (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
          ) ;
      (path-write-text f (string-join lines "\n"))
      (let ((reader (make-view-reader term (view-content parsed) (lambda (result) #t))))
        (check-true (read-only-preview? reader))
        (check-true (preview-fullscreen? reader 80))
        ;; Tab 切到半屏：preview-fullscreen? 返回 #f
        (component-handle-input reader 'tab)
        (check-false (preview-fullscreen? reader 80))
        ;; 再 Tab 切回全屏：返回 #t
        (component-handle-input reader 'tab)
        (check-true (preview-fullscreen? reader 80))
      ) ;let
    ) ;let*
  ) ;lambda
) ;with-temp-dir

;; Git 差异阅读器：方向键切换文件，j/k 滚动，v 切换全文，Esc 退出

(define (check-diff-reader)
  (let* ((parsed (parse-view-args '("--ref" "main")))
         (term (make-virtual-terminal 90 20))
         (git
           (lambda args (check (run (cons "git" args) :stdin 'null :stdout 'discard) => 0))
         ) ;git
        ) ;
    (git "init" "-b" "main")
    (git "config" "core.autocrlf" "false")
    (path-write-text "a.txt" "old\n")
    (path-write-text "b.txt" "old\n")
    (git "add" "a.txt" "b.txt")
    (git "-c" "user.name=Test" "-c" "user.email=test@example.org" "commit"
      "--no-gpg-sign" "-m" "base"
    ) ;git
    (path-write-text "a.txt" "new-a\n")
    (path-write-text "b.txt" "new-b\n")
    (let* ((finished #f)
           (reader (make-view-reader term
                     (view-content parsed)
                     (lambda (result) (set! finished result))
                   ) ;make-view-reader
           ) ;reader
          ) ;
      (check-true (component? reader))
      ;; 差异阅读器始终全屏：声明预览元数据并回收应用页脚
      (check-true (read-only-preview? reader))
      (check-true (preview-fullscreen? reader 90))
      (let ((lines (component-render reader 90)))
        (check-true (string-contains? (string-join lines "\n") "Git Diff: main"))
        (check-true (any (lambda (l) (string-contains? l "+new-a")) lines))
      ) ;let
      ;; 切换文件并滚动不退出
      (component-handle-input reader 'down)
      (component-handle-input reader "j")
      (check finished => #f)
      ;; v 切换全文再切回
      (component-handle-input reader "v")
      (component-handle-input reader "v")
      (check finished => #f)
      ;; Esc 退出
      (component-handle-input reader 'escape)
      (check finished => #f)
    ) ;let*
  ) ;let*
) ;define

(with-temp-dir
  (lambda (dir)
    (let ((cwd (getcwd)))
      (dynamic-wind (lambda () (chdir dir)) check-diff-reader (lambda () (chdir cwd)))
    ) ;let
  ) ;lambda
) ;with-temp-dir

;; view-plain-text 输出清理后的原文，不含 ANSI 控制序列
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "code.scm")))
           (parsed (parse-view-args (list f)))
          ) ;
      (path-write-text f "(define x 42)\n")
      (let ((out
              (with-output-to-string (lambda () (view-plain-text (view-content parsed))))
            ) ;out
           ) ;
        (check out => "(define x 42)\n")
        (check-false (string-contains? out "\x1b;["))
      ) ;let
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)
