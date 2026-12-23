;; plan-save-extension-factory
;; 注册为 "plan-save" 工厂的构造过程：args 形如 (list markdown cwd)，done 为前台回调，
;; 返回 make-plan-save-extension-component 构造的扩展组件。
;;
;; 语法
;; ----
;; (plan-save-extension-factory)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; extension-component-factory?，工厂名为 "plan-save"，make 接收 (args done)。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (only (liii path)
    path
    path->string
    path-join
    path-temp-dir
    path-exists?
    path-mkdir
    path-rmdir
    path-unlink
    path-dir?
  ) ;only
  (liii pi code core extensions)
  (gfcode app interactive plan-save)
) ;import
(check-set-mode! 'report-failed)

;; 工厂构造：名称为 "plan-save"，make 产出扩展组件
(let* ((factory (plan-save-extension-factory))
       (d (path->string (path-join (path-temp-dir) "gf-plan-save-factory")))
       (comp ((extension-component-factory-make factory)
              (list "Plan:\n1. X" d)
              (lambda (r) #t)
             ) ;
       ) ;comp
      ) ;
  (path-mkdir (path d) :parents #t :exist-ok #t)
  (check (extension-component-factory-name factory) => "plan-save")
  (check-true (extension-component? comp))
  (path-unlink (path->string (path-join d "x.md")) #t)
  (when (path-dir? (path d))
    (path-rmdir d)
  ) ;when
) ;let*

(check-report)
