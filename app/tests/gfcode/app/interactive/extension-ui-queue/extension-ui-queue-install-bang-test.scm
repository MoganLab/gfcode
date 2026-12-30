;; extension-ui-queue-install!
;; 前台无选择器时直接安装请求，有选择器时挂起视图安装或排队等待；视图挂起后若安装失败或未激活选择器则自动恢复视图。
;;
;; 语法
;; ----
;; (extension-ui-queue-install! app install answers)
;;
;; 参数
;; ----
;; app : pi-app 交互应用实例
;; install : 无参安装过程
;; answers : 回答通道
;;
;; 返回值
;; ----
;; 无指定返回值。前台选择器被占用且无法挂起时请求进入队列。

(import (scheme base)
  (liii check)
  (liii go)
  (liii path)
  (liii tempfile)
  (liii tui)
  (liii tui component)
  (gfcode app interactive app)
  (gfcode app interactive app-submit)
  (gfcode app interactive app-view)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-queue)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (app msg) #t)
            ) ;make-pi-app
       ) ;app
       (installed '())
       (answers (make-chan 2))
      ) ;
  (extension-ui-queue-install! app
    (lambda () (set! installed (cons 'direct installed)))
    answers
  ) ;extension-ui-queue-install!
  (check installed => '(direct))
  (handle-extension-ui! app 'select "first" '("a" "b"))
  (extension-ui-queue-install! app
    (lambda () (set! installed (cons 'queued installed)))
    answers
  ) ;extension-ui-queue-install!
  (check (chan-try-recv! answers 'missing) => 'missing)
  (extension-ui-queue-drain! app)
  (check installed => '(direct))
) ;let*

(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "a.txt")))
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :cwd dir :handler (lambda _ #t)))
           (answers (make-chan 1))
          ) ;
      (path-write-text f "content\n")
      (pi-app-submit! app (string-append "/view " f))
      (check-true (pi-app-view-active? app))
      (check-catch 'install-error
        (extension-ui-queue-install! app
          (lambda () (error 'install-error "failed install"))
          answers
        ) ;extension-ui-queue-install!
      ) ;check-catch
      (check-true (pi-app-view-active? app))
      (check-false (pi-app-view-suspended? app))
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "a.txt")))
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :cwd dir :handler (lambda _ #t)))
           (answers (make-chan 1))
          ) ;
      (path-write-text f "content\n")
      (pi-app-submit! app (string-append "/view " f))
      (check-true (pi-app-view-active? app))
      (extension-ui-queue-install! app
        (lambda () #f)
        answers
      ) ;extension-ui-queue-install!
      (check-true (pi-app-view-active? app))
      (check-false (pi-app-view-suspended? app))
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)
