;; completion-input!
;; 在虚拟终端验证菜单内按键、写回与布局。
;; 语法
;; ----
;; (completion-input! app ed key submit!)
;; 参数
;; ----
;; app、ed 为应用与编辑器，key 为按键，submit! 执行选中的命令。
;; 返回值
;; ----
;; 菜单确认文件只编辑输入，不提交。

(import (scheme base)
  (liii check)
  (liii string)
  (liii time)
  (gfcode app interactive app-completion)
  (liii os)
  (liii tempfile)
  (liii path)
  (liii tui)
  (liii pi agent queue)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (root)
    (define (local s)
      (path->string (path-join root s))
    ) ;define
    (define term (make-virtual-terminal :width 100 :height 40))
    (define app
      (make-pi-app
        :terminal term
        :cwd      root
        :handler  (lambda args (error "unexpected submission"))
      ) ;make-pi-app
    ) ;define
    (define ed (pi-app-editor app))
    (define (key! k)
      (pi-app-handle-input! app k)
      (let loop
        ((left 400))
        (completion-poll! app)
        (when (and (> left 0) (%pi-app-completion app) (not (menu)))
          (sleep 0.01)
          (loop (- left 1))
        ) ;when
      ) ;let
    ) ;define
    (define (menu)
      (pi-app-completion-menu app)
    ) ;define
    (mkdir (local "src"))
    (mkdir (local "src/目录 A"))
    (for-each (lambda (s) (path-write-text (local s) ""))
      '("src/a" "src/b" "src/c" "src/d" "src/e" "src/f" "src/目录 A/test")
    ) ;for-each
    (editor-set-text! ed "first\nsrc/RIGHT\nlast")
    (editor-set-cursor! ed 1 4)
    (key! 'tab)
    (check (length (select-list-items (menu))) => 7)
    (check (pi-app-slash-command-menu app) => #f)
    (pi-app-render! app)
    (let ((lines (map strip-ansi (alt-screen-lines (pi-app-screen app)))))
      (check-true (string-contains? (list-ref lines 32) "目录 A/"))
      (check-true (string-contains? (list-ref lines 36) "src/d"))
      (check-true (string-contains? (list-ref lines 37) "(1/7)"))
    ) ;let
    (let ((selector (make-select-list (select-list-items (menu)) 5)))
      (%pi-app-active-selector-set! app selector)
      (key! 'down)
      (check (select-list-selected-index selector) => 1)
      (check (menu) => #f)
      (%pi-app-active-selector-set! app #f)
      (key! 'tab)
    ) ;let
    (key! 'down)
    (key! 'page-down)
    (check (select-list-selected-index (menu)) => 6)
    (key! 'page-up)
    (key! 'up)
    (key! 'enter)
    (check (editor-lines ed) => '("first" "\"src/目录 A/\"RIGHT" "last"))
    (check (editor-cursor ed) => '(1 10))
    (check (menu) => #f)
    (key! 'tab)
    (check (editor-lines ed) => '("first" "\"src/目录 A/test\"RIGHT" "last"))
    (key! 'ctrl-z)
    (check (editor-cursor ed) => '(1 10))
    (editor-set-text! ed "src/")
    (editor-set-cursor! ed 0 4)
    (key! 'tab)
    (key! "b")
    (check (length (select-list-items (menu))) => 1)
    (key! 'enter)
    (check (editor-text ed) => "src/b")
    (check (editor-history-list ed) => '())
    (check (pi-app-chat app) => '())
    (check (pi-queue-idle? (pi-app-queue app)) => #t)
    (check (pi-queue-length (pi-app-queue app)) => 0)
    (editor-set-text! ed "src/")
    (editor-set-cursor! ed 0 4)
    (key! 'tab)
    (editor-set-cursor! ed 0 1)
    (key! 'enter)
    (check (editor-text ed) => "src/")
    (check (menu) => #f)
    (check (editor-history-list ed) => '())
    (editor-set-cursor! ed 0 4)
    (key! 'tab)
    (key! 'left)
    (check (menu) => #f)
    (check (editor-cursor ed) => '(0 3))
    (editor-set-text! ed "/moRIGHT\nkeep")
    (editor-set-cursor! ed 0 3)
    (key! 'tab)
    (key! 'tab)
    (check (editor-lines ed) => '("/model RIGHT" "keep"))
    (check (editor-cursor ed) => '(0 7))
    (key! 'ctrl-z)
    (check (editor-lines ed) => '("/moRIGHT" "keep"))
  ) ;lambda
) ;with-temp-dir

(check-report)
