;; preview-fullscreen?
;; 查询 plan.md 只读预览当前是否处于全屏；其余预览返回 #f。
;;
;; 语法
;; ----
;; (preview-fullscreen? comp width)
;;
;; 参数
;; ----
;; comp : any 待查询的组件；width : integer? 当前渲染宽度。
;;
;; 返回值
;; ------
;; boolean?
;; comp 为 plan.md 只读预览且当前 mode 为 full 时返回 #t；
;; 半屏、非 plan.md 预览、普通组件或非组件对象返回 #f。

(import (scheme base)
  (liii check)
  (liii list)
  (liii tui)
  (liii tui component)
  (gfcode view preview)
) ;import
(check-set-mode! 'report-failed)

;; plan.md 自动全屏（40 行超过半屏 body）：preview-fullscreen? 返回 #t
(let* ((term (make-virtual-terminal 60 30))
       (comp
         (make-markdown-preview term
           "plan.md"
           (map (lambda (n) (format #f "Line ~D" n)) (iota 40 1))
           (lambda (v) #f)
           :height 'auto
         ) ;make-markdown-preview
       ) ;comp
      ) ;
  (check-true (preview-fullscreen? comp 60))
) ;let*

;; plan.md 半屏（短计划）：返回 #f
(let* ((term (make-virtual-terminal 60 30))
       (comp (make-markdown-preview term "plan.md" '("a" "b") (lambda (v) #f) :height 'auto)
       ) ;comp
      ) ;
  (check-false (preview-fullscreen? comp 60))
) ;let*

;; plan.md 全屏 Tab 切到半屏后：返回 #f；再切回全屏：返回 #t
(let* ((term (make-virtual-terminal 60 30))
       (comp
         (make-markdown-preview term
           "plan.md"
           (map (lambda (n) (format #f "Line ~D" n)) (iota 40 1))
           (lambda (v) #f)
           :height 'auto
         ) ;make-markdown-preview
       ) ;comp
      ) ;
  (check-true (preview-fullscreen? comp 60))
  (component-handle-input comp 'tab)
  (check-false (preview-fullscreen? comp 60))
  (component-handle-input comp 'tab)
  (check-true (preview-fullscreen? comp 60))
) ;let*

;; 非 plan.md 预览（Code Review）即使全屏也返回 #f
(let* ((term (make-virtual-terminal 60 30))
       (comp
         (make-markdown-preview term
           "Code Review"
           (map (lambda (n) (format #f "Line ~D" n)) (iota 40 1))
           (lambda (v) #f)
           :height 'auto
         ) ;make-markdown-preview
       ) ;comp
      ) ;
  (component-handle-input comp 'tab)
  (check-false (preview-fullscreen? comp 60))
) ;let*

;; make-file-preview 构造的阅读器不回收页脚：返回 #f
(let* ((term (make-virtual-terminal 60 30))
       (comp (make-file-preview term "note.md" '("a" "b") (lambda (v) #f)))
      ) ;
  (check-false (preview-fullscreen? comp 60))
) ;let*

;; 普通组件与非组件对象：返回 #f
(check-false (preview-fullscreen? (make-text "plain") 60))
(check-false (preview-fullscreen? "not a component" 60))
(check-false (preview-fullscreen? #f 60))

;; 标记被覆盖丢失 preview-mode 槽位后：返回 #f
(let* ((term (make-virtual-terminal 60 30))
       (comp
         (make-markdown-preview term
           "plan.md"
           (map (lambda (n) (format #f "Line ~D" n)) (iota 40 1))
           (lambda (v) #f)
           :height 'auto
         ) ;make-markdown-preview
       ) ;comp
      ) ;
  (check-true (preview-fullscreen? comp 60))
  (component-data-set! comp '(read-only-preview))
  (check-false (preview-fullscreen? comp 60))
) ;let*

;; 终端缩放：plan.md 全屏缩放后仍随实际 mode 变化
(let* ((term (make-virtual-terminal 80 30))
       (comp
         (make-markdown-preview term
           "plan.md"
           (map (lambda (n) (format #f "Line ~D" n)) (iota 40 1))
           (lambda (v) #f)
           :height 'auto
         ) ;make-markdown-preview
       ) ;comp
      ) ;
  (check-true (preview-fullscreen? comp 80))
  (virtual-terminal-resize! term 20 30)
  (check-true (preview-fullscreen? comp 20))
) ;let*

(check-report)
