;; extension-ui-state-ref / extension-ui-state-set! / extension-ui-state-remove!
;; Status 与 Widget 集合的查询、更新与删除。
;;
;; 语法
;; ----
;; (extension-ui-state-ref state kind title)
;; (extension-ui-state-set! state kind title value)
;; (extension-ui-state-remove! state kind title)
;;
;; 参数
;; ----
;; state : extension-ui-state?
;; kind : symbol，status 或 widget
;; title : 字符串标题或键
;; value : 字符串、行列表或 #f；#f 触发删除
;;
;; 返回值
;; ----
;; ref 返回对应值或 #f；set! 与 remove! 无返回值，原地更新状态。
;; 同名更新先移除旧项再追加到末尾；同标题的不同 kind 互不覆盖。

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

;; 写入与查询：字符串 Status 与多行 Widget 共存
(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (extension-ui-state-set! state 'status "plan-mode" "📝 plan")
  (extension-ui-state-set! state 'widget "plan-mode" '("1. ☐ 步骤"))
  (check (extension-ui-state-ref state 'status "plan-mode") => "📝 plan")
  (check (extension-ui-state-ref state 'widget "plan-mode") => '("1. ☐ 步骤"))
  (check (extension-ui-state-ref state 'status "other") => #f)
) ;let*

;; 值视图按插入顺序返回
(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (extension-ui-state-set! state 'status "a" "A")
  (extension-ui-state-set! state 'status "b" "B")
  (check (extension-ui-state-values state) => '("A" "B"))
) ;let*

;; 同名更新覆盖值并移到末尾
(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (extension-ui-state-set! state 'status "a" "A1")
  (extension-ui-state-set! state 'status "b" "B")
  (extension-ui-state-set! state 'status "a" "A2")
  (check (extension-ui-state-ref state 'status "a") => "A2")
  (check (extension-ui-state-values state) => '("B" "A2"))
) ;let*

;; 同标题的不同 kind 互不覆盖
(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (extension-ui-state-set! state 'status "plan-mode" "📝 plan")
  (extension-ui-state-set! state 'widget "plan-mode" '("1. ☐ 步骤"))
  (check (extension-ui-state-values state) => (list "📝 plan" '("1. ☐ 步骤")))
) ;let*

;; 传 #f 等同删除
(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (extension-ui-state-set! state 'status "a" "A")
  (extension-ui-state-set! state 'status "a" #f)
  (check (extension-ui-state-ref state 'status "a") => #f)
  (check (extension-ui-state-values state) => '())
) ;let*

;; 删除不存在的键幂等无副作用
(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (extension-ui-state-set! state 'status "a" "A")
  (extension-ui-state-remove! state 'status "missing")
  (check (extension-ui-state-values state) => '("A"))
) ;let*

;; 连续删除已存在的键幂等
(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (extension-ui-state-set! state 'widget "progress" '("one"))
  (extension-ui-state-remove! state 'widget "progress")
  (extension-ui-state-remove! state 'widget "progress")
  (check (extension-ui-state-ref state 'widget "progress") => #f)
  (check (extension-ui-state-values state) => '())
) ;let*

(check-report)
