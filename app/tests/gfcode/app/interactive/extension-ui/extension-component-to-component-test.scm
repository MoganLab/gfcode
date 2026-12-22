;; extension-component->component
;; 将 <extension-component> 记录适配为 TUI component。
;;
;; 语法
;; ----
;; (extension-component->component extcomp done)
;;
;; 参数
;; ----
;; extcomp : extension-component 扩展组件记录。
;; done : procedure 完成回调（记录于 component-data）。
;;
;; 返回值
;; ----
;; component TUI 组件；render 委托给记录，component-data 携带光标回调。

(import (scheme base)
  (liii check)
  (liii tui component)
  (liii pi code core extensions render)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)

(let* ((ext
         (make-extension-component
           :render       (lambda (w) (list (number->string w)))
           :handle-input (lambda (k) #t)
         ) ;make-extension-component
       ) ;ext
       (comp (extension-component->component ext (lambda (v) #t)))
      ) ;
  (check-true (component? comp))
  (check (component-render comp 42) => '("42"))
  (check (car (component-data comp)) => 'extension-custom)
) ;let*

(check-report)
