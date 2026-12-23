;; make-plan-save-extension-component
;; 把纯组件包装为扩展组件（make-extension-component），供规划态经 custom UI 调用。
;;
;; 语法
;; ----
;; (make-plan-save-extension-component markdown cwd done)
;;
;; 参数
;; ----
;; markdown : string cwd : string done : procedure
;;
;; 返回值
;; ----
;; extension-component?；handle-input 委托给内部组件，done 回传目标路径或 #f。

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
  ) ;only
  (liii pi code core extensions)
  (gfcode app interactive plan-save)
) ;import
(check-set-mode! 'report-failed)

;; 扩展组件包装：handle-input 委托内部组件；保存成功后 done 收到路径
(let* ((d (path->string (path-join (path-temp-dir) "gf-plan-save-ext")))
       (target (path->string (path-join d "plan.md")))
       (result #f)
       (comp (make-plan-save-extension-component "Plan:\n1. Step"
               d
               (lambda (r) (set! result r))
             ) ;make-plan-save-extension-component
       ) ;comp
      ) ;
  (path-mkdir (path d) :parents #t :exist-ok #t)
  (check-true (extension-component? comp))
  (let ((screen (string-join ((extension-component-render comp) 90) "\n")))
    (check-true (string-contains? screen "Enter a .md file path:"))
  ) ;let
  (for-each (lambda (c) ((extension-component-handle-input comp) c))
    (string->list "plan.md")
  ) ;for-each
  ((extension-component-handle-input comp) 'enter)
  (check (string=? result target) => #t)
  (check (path-read-text (path target)) => "Plan:\n1. Step")
  (path-unlink target #t)
  (when (path-dir? (path d))
    (path-rmdir d)
  ) ;when
) ;let*

(check-report)
