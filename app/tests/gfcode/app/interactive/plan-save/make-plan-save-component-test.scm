;; make-plan-save-component
;; 计划另存组件：用户输入 .md 路径，把当前计划 Markdown 全文写入文件，
;; 服务规划态预览菜单与执行态回看菜单。
;;
;; 语法
;; ----
;; (make-plan-save-component markdown cwd done)
;;
;; 参数
;; ----
;; markdown : string 计划全文 Markdown。
;; cwd : string 会话工作目录，用于解析相对路径。
;; done : procedure 完成回调，成功收到目标绝对路径字符串，取消收到 #f。
;;
;; 返回值
;; ----
;; 成功保存写入完整 Markdown（含标题、空行、Plan: 步骤）到目标文件并回调路径；
;; 非 .md 后缀、空输入与写入失败只提示，允许重新输入；Esc 取消回调 #f；
;; 目标文件已存在时进入覆盖确认，Enter 写入、Esc 返回编辑不覆盖。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii string)
  (only (liii path)
    path
    path->string
    path-join
    path-temp-dir
    path-exists?
    path-read-text
    path-mkdir
    path-rmdir
    path-unlink
    path-dir?
    path-write-text
  ) ;only
  (liii tui component)
  (gfcode app interactive plan-save)
) ;import
(check-set-mode! 'report-failed)

(define sample-markdown
  "# 登录系统\n\n目标：用户可登录。\n\nPlan:\n1. 调整配置读取顺序。\n2. 运行测试验证回退行为。"
) ;define

(define (cleanup-file p)
  (when (path-exists? (path p))
    (path-unlink p #t)
  ) ;when
) ;define

(define (cleanup-dir p)
  (when (path-dir? (path p))
    (path-rmdir p)
  ) ;when
) ;define

;; 成功保存：输入相对路径，Enter 写入，回调收到绝对路径，文件内容与全文一致
(let* ((d (path->string (path-join (path-temp-dir) "gf-plan-save-ok")))
       (sub (path->string (path-join d "out")))
       (target (path->string (path-join sub "plan.md")))
       (result #f)
       (comp (make-plan-save-component sample-markdown d (lambda (r) (set! result r))))
      ) ;
  (path-mkdir (path d) :parents #t :exist-ok #t)
  (for-each (lambda (c) (component-handle-input comp c))
    (string->list "out/plan.md")
  ) ;for-each
  (component-handle-input comp 'enter)
  (check (string=? result target) => #t)
  (check (path-read-text (path target)) => sample-markdown)
  (cleanup-file target)
  (cleanup-dir sub)
  (cleanup-dir d)
) ;let*

;; 非 .md 后缀：只提示，不保存，Esc 取消回调 #f
(let* ((d (path->string (path-join (path-temp-dir) "gf-plan-save-bad")))
       (result #f)
       (comp (make-plan-save-component sample-markdown d (lambda (r) (set! result r))))
      ) ;
  (path-mkdir (path d) :parents #t :exist-ok #t)
  (for-each (lambda (c) (component-handle-input comp c))
    (string->list "notes.txt")
  ) ;for-each
  (component-handle-input comp 'enter)
  (check-false result)
  (component-handle-input comp 'escape)
  (check result => #f)
  (cleanup-dir d)
) ;let*

;; 覆盖确认：文件已存在时进入确认，Enter 覆盖，回调收到路径
(let* ((d (path->string (path-join (path-temp-dir) "gf-plan-save-overwrite")))
       (existing (path->string (path-join d "old.md")))
       (result #f)
       (comp (make-plan-save-component sample-markdown d (lambda (r) (set! result r))))
      ) ;
  (path-mkdir (path d) :parents #t :exist-ok #t)
  (path-write-text existing "old content")
  (for-each (lambda (c) (component-handle-input comp c)) (string->list "old.md"))
  (component-handle-input comp 'enter)
  ;; 已存在：进入确认，未保存
  (check-false result)
  (component-handle-input comp 'enter)
  (check (string=? result existing) => #t)
  (check (path-read-text (path existing)) => sample-markdown)
  (cleanup-file existing)
  (cleanup-dir d)
) ;let*

;; 覆盖确认取消：Esc 返回编辑，不覆盖，保留原内容，再 Esc 取消
(let* ((d (path->string (path-join (path-temp-dir) "gf-plan-save-overwrite-cancel")))
       (existing (path->string (path-join d "keep.md")))
       (result #f)
       (comp (make-plan-save-component sample-markdown d (lambda (r) (set! result r))))
      ) ;
  (path-mkdir (path d) :parents #t :exist-ok #t)
  (path-write-text existing "keep me")
  (for-each (lambda (c) (component-handle-input comp c)) (string->list "keep.md"))
  (component-handle-input comp 'enter)
  (component-handle-input comp 'escape)
  ;; 返回编辑，未覆盖
  (check-false result)
  (check (path-read-text (path existing)) => "keep me")
  (component-handle-input comp 'escape)
  (check result => #f)
  (cleanup-file existing)
  (cleanup-dir d)
) ;let*

;; 取消：Esc 直接回调 #f，不写文件
(let* ((d (path->string (path-join (path-temp-dir) "gf-plan-save-cancel")))
       (result 'pending)
       (comp (make-plan-save-component sample-markdown d (lambda (r) (set! result r))))
      ) ;
  (path-mkdir (path d) :parents #t :exist-ok #t)
  (component-handle-input comp 'escape)
  (check result => #f)
  (cleanup-dir d)
) ;let*

(check-report)
