;; make-read-only-preview
;; 基于自定义 render-lines 过程构造只读预览组件，支持可选参数配置高度、独立模式、取消行为及全屏页脚回收。
;;
;; 语法
;; ----
;; (make-read-only-preview term title render-lines on-finish [height] [standalone?] [cancellable?] [reclaim-full?])
;;
;; 参数
;; ----
;; term : terminal? 提供终端尺寸。
;; title : string? 预览标题。
;; render-lines : procedure? 接收宽度并返回渲染后的行列表。
;; on-finish : procedure? Enter 或取消时回调。
;; height : symbol? 默认 'half，可传 'full 或 'auto。
;; standalone? : boolean? 默认 #f。
;; cancellable? : boolean? 默认 #t，为 #f 时忽略 Esc/Ctrl+C。
;; reclaim-full? : boolean? 默认 #f，为 #t 时全屏回收应用页脚空间并标记 preview-mode。
;;
;; 返回值
;; ----
;; component?，可滚动的只读预览组件；reclaim-full? 为真时 preview-fullscreen? 在全屏返回 #t。

(import (scheme base)
  (liii check)
  (liii tui)
  (liii tui component)
  (gfcode view preview)
) ;import
(check-set-mode! 'report-failed)

(let* ((term (make-virtual-terminal 60 20))
       (result 'pending)
       (comp (make-read-only-preview term
               "Custom"
               (lambda (w) '("line-1" "line-2" "line-3"))
               (lambda (v) (set! result v))
               'full
               #f
               #t
               #t
             ) ;make-read-only-preview
       ) ;comp
      ) ;
  (check-true (component? comp))
  (check-true (read-only-preview? comp))
  (check (preview-fullscreen? comp 60) => #t)
  (component-handle-input comp 'escape)
  (check result => #f)
) ;let*

(let ((comp (make-read-only-preview (make-virtual-terminal 60 20)
              "Defaults"
              (lambda (w) '("only"))
              (lambda (v) #t)
            ) ;make-read-only-preview
      ) ;comp
     ) ;
  (check-false (preview-fullscreen? comp 60))
  (check-true (read-only-preview? comp))
) ;let

(check-report)
