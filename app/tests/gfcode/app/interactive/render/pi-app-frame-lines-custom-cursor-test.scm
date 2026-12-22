;; pi-app-frame-lines
;; 挂载的组件 component-data 携带 ('extension-custom cursor-proc done) 时，
;; 整帧渲染采用 cursor-proc 返回的 (row col) 作为硬件光标位置。
;;
;; 语法
;; ----
;; (pi-app-frame-lines app)
;;
;; 参数
;; ----
;; app : pi-app? 交互式应用实例。
;;
;; 返回值
;; ----
;; (values list pair) 帧行列表与光标坐标 (cons x y)。

(import (scheme base)
  (liii check)
  (liii tui)
  (liii tui component)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  ;; 光标回调返回 (row 3 col 7)：验证与默认 '(6 2) 区分开
  (define comp
    (make-component
      :render       (lambda (c w) '("extension custom body"))
      :handle-input (lambda (c k) #t)
    ) ;make-component
  ) ;define
  (component-data-set! comp
    (list 'extension-custom (lambda (w) (list 3 7)) (lambda (v) #t))
  ) ;component-data-set!
  (%pi-app-active-selector-set! app comp)
  (let-values (((lines cur) (pi-app-frame-lines app)))
    ;; cur 是 (cons x y)，其中 x = col (7)，y = input-base + row
    (check (car cur) => 7)
    (check-true (>= (cdr cur) 3))
  ) ;let-values
) ;let*

(check-report)
