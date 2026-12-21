;; read-only-preview?
;; 判定组件是否为 make-markdown-preview/make-file-preview 构造的只读预览。
;;
;; 语法
;; ----
;; (read-only-preview? comp)
;;
;; 参数
;; ----
;; comp : any
;; 待判定的对象。
;;
;; 返回值
;; ----
;; boolean?
;; comp 为只读预览组件时返回 #t；非组件或 component-data 不含
;; 'read-only-preview 标记时返回 #f。主循环据此在忙时把 Esc 仅交给预览处理，
;; 不发出全局中止信号。

(import (scheme base)
  (liii check)
  (liii tui)
  (liii tui component)
  (gfcode view preview)
) ;import
(check-set-mode! 'report-failed)

;; make-markdown-preview 构造的组件被识别为只读预览
(let* ((term (make-virtual-terminal 60 20))
       (comp (make-markdown-preview term "plan.md" '("a" "b") (lambda (v) #f)))
      ) ;
  (check-true (read-only-preview? comp))
) ;let*

;; make-file-preview 构造的组件被识别为只读预览
(let* ((term (make-virtual-terminal 60 20))
       (comp (make-file-preview term "note.md" '("a" "b") (lambda (v) #f)))
      ) ;
  (check-true (read-only-preview? comp))
) ;let*

;; 普通组件（make-text）不被识别为只读预览
(check-false (read-only-preview? (make-text "plain")))
;; 非组件对象不被识别
(check-false (read-only-preview? "not a component"))
(check-false (read-only-preview? #f))

;; 标记随 component-data 保留：写入含 'read-only-preview 的列表仍可识别
(let* ((term (make-virtual-terminal 60 20))
       (comp (make-markdown-preview term "plan.md" '("a") (lambda (v) #f)))
      ) ;
  (component-data-set! comp (list 'plan-review 'read-only-preview))
  (check-true (read-only-preview? comp))
  ;; 不含标记时识别失败
  (component-data-set! comp (list 'plan-review))
  (check-false (read-only-preview? comp))
) ;let*

(check-report)
