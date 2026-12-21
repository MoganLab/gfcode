;; pi-app-submit-view!
;; 解析 /view 参数并打开只读阅读器，或用 flash 提示帮助/无差异/错误。
;;
;; 语法
;; ----
;; (pi-app-submit-view! app text)
;;
;; 参数
;; ----
;; app : pi-app?
;; text : string?
;; 完整的 /view 命令文本（"/view" 或 "/view <args>"）。
;;
;; 返回值
;; ----
;; 无返回值；副作用为安装阅读器或 flash 提示。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (only (liii os) getcwd chdir)
  (liii path)
  (liii subprocess run)
  (liii string)
  (liii tempfile)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive app-submit)
  (gfcode app interactive app-view)
  (gfcode app interactive state)
) ;import
(check-set-mode! 'report-failed)

;; 1. 文件成功打开阅读器，Esc 关闭
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "a.md")))
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :cwd dir :handler (lambda _ #t)))
          ) ;
      (path-write-text f "# hello\n")
      (pi-app-submit-view! app (string-append "/view " f))
      (check-true (pi-app-view-active? app))
      (pi-app-handle-input! app 'escape)
      (check-false (pi-app-view-active? app))
    ) ;let*
  ) ;lambda
) ;with-temp-dir

;; 2. 参数错误：flash 提示，不打开阅读器
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda _ #t)))
      ) ;
  (pi-app-submit-view! app "/view a b")
  (check-false (pi-app-view-active? app))
  (check-true (string-contains? (pi-app-flash-message app) "Usage:"))
) ;let*

;; 3. --ref 错误：flash 提示
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda _ #t)))
      ) ;
  (pi-app-submit-view! app "/view --ref")
  (check-false (pi-app-view-active? app))
  (check-true (string-contains? (pi-app-flash-message app) "--ref"))
) ;let*

;; 4. 不存在的文件：flash 错误
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "nope.txt")))
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :cwd dir :handler (lambda _ #t)))
          ) ;
      (pi-app-submit-view! app (string-append "/view " f))
      (check-false (pi-app-view-active? app))
      (check-true (string-contains? (pi-app-flash-message app) "nope.txt"))
    ) ;let*
  ) ;lambda
) ;with-temp-dir

;; 5. 二进制文件：flash 错误
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "blob.bin")))
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :cwd dir :handler (lambda _ #t)))
          ) ;
      (path-write-bytes f (bytevector 65 0 66))
      (pi-app-submit-view! app (string-append "/view " f))
      (check-false (pi-app-view-active? app))
      (check-true (string-contains? (pi-app-flash-message app) "binary"))
    ) ;let*
  ) ;lambda
) ;with-temp-dir

;; 6. 帮助：flash 提示用法
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda _ #t)))
      ) ;
  (pi-app-submit-view! app "/view --help")
  (check-false (pi-app-view-active? app))
  (check-true (string-contains? (pi-app-flash-message app) "/view"))
) ;let*

;; 7. Git 差异：无差异 flash，有差异打开阅读器

(define (check-git)
  (define (git . args)
    (check (run (cons "git" args) :stdin 'null :stdout 'discard) => 0)
  ) ;define
  (let* ((vt (make-virtual-terminal :width 90 :height 20))
         (app (make-pi-app :terminal vt :handler (lambda _ #t)))
        ) ;
    (git "init" "-b" "main")
    (git "config" "core.autocrlf" "false")
    (path-write-text "f.txt" "old\n")
    (git "add" "f.txt")
    (git "-c" "user.name=T" "-c" "user.email=t@e.org" "commit" "--no-gpg-sign"
      "-m" "base"
    ) ;git
    ;; 无差异
    (pi-app-submit-view! app "/view --ref main")
    (check-false (pi-app-view-active? app))
    (check-true (string-contains? (pi-app-flash-message app) "No diff."))
    ;; 有差异
    (path-write-text "f.txt" "new\n")
    (pi-app-submit-view! app "/view --ref main")
    (check-true (pi-app-view-active? app))
    (pi-app-handle-input! app 'escape)
    (check-false (pi-app-view-active? app))
  ) ;let*
) ;define

(with-temp-dir
  (lambda (dir)
    (let ((cwd (getcwd)))
      (dynamic-wind (lambda () (chdir dir)) check-git (lambda () (chdir cwd)))
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
