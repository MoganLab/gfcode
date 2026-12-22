;; make-extension-component
;; 构造扩展组件记录，承载 render/handle-input/handle-mouse/invalidate/cursor-position。
;;
;; 语法
;; ----
;; (make-extension-component :render proc [:handle-input proc] ...)
;;
;; 参数
;; ----
;; render : procedure，接收 width 返回行列表。
;; handle-input : procedure 或 #f，接收按键。
;; handle-mouse : procedure 或 #f，接收鼠标事件。
;; invalidate : procedure 或 #f，标记脏区。
;; cursor-position : procedure 或 #f，返回 (row col)。
;;
;; 返回值
;; ----
;; extension-component
;; 新建的组件记录。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(let ((comp
        (make-extension-component
          :render (lambda (w) (list (string-append "w=" (number->string w))))
          :handle-input (lambda (key) (eq? key 'enter))
          :handle-mouse (lambda (ev) #t)
          :invalidate (lambda () 'invalidated)
          :cursor-position (lambda (w) '(0 1))
        ) ;make-extension-component
      ) ;comp
     ) ;
  (check-true (extension-component? comp))
  (check ((extension-component-render comp) 10) => '("w=10"))
  (check ((extension-component-handle-input comp) 'enter) => #t)
  (check ((extension-component-handle-input comp) 'esc) => #f)
  (check ((extension-component-invalidate comp)) => 'invalidated)
  (check ((extension-component-cursor-position comp) 10) => '(0 1))
) ;let

;; 缺省字段为 #f
(let ((comp (make-extension-component :render (lambda (w) '()))))
  (check-false (extension-component-handle-input comp))
  (check-false (extension-component-handle-mouse comp))
  (check-false (extension-component-invalidate comp))
  (check-false (extension-component-cursor-position comp))
) ;let

(check-false (extension-component? 'nope))

(check-report)
