;; pi-app-todos-snapshot
;; 读取当前 Todo 结构化快照并转换为 todo-item 列表。
;;
;; 语法
;; ----
;; (pi-app-todos-snapshot app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; (list todo-item?)
;; 过滤非法条目后的有效快照列表；无快照或快照为空/非法时返回 '()。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan" "../guard")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode view todo-item)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive app-todos)
) ;import
(check-set-mode! 'report-failed)

(define (make-app)
  (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))
) ;define

(let ((app (make-app)))
  (check (pi-app-todos-snapshot app) => '())
  (%pi-app-todos-snapshot-set! app '())
  (check (pi-app-todos-snapshot app) => '())
  (%pi-app-todos-snapshot-set! app
    '(((id . 5)
       (title . "修复布局")
       (status . pending)
       (severity . "High")
       (location . "render.scm:86")
       (description . "完整描述"))
      ((id . 3)
       (title . "异常退出")
       (status . in-progress)
       (description . "第二项")))
  ) ;%pi-app-todos-snapshot-set!
  (let ((items (pi-app-todos-snapshot app)))
    (check (map todo-item-id items) => '(5 3))
    (check (map todo-item-title items) => '("修复布局" "异常退出"))
    (check (map todo-item-status items) => '(pending in-progress))
    (check (todo-item-severity (car items)) => "High")
    (check (todo-item-location (car items)) => "render.scm:86")
    (check (todo-item-description (car items)) => "完整描述")
  ) ;let
  (%pi-app-todos-snapshot-set! app
    (append (%pi-app-todos-snapshot app)
      (list 'bad
        '((id . 0) (title . "零编号") (status . pending))
        '((id . 2) (title . "坏状态") (status . bogus))
      ) ;list
    ) ;append
  ) ;%pi-app-todos-snapshot-set!
  (check (map todo-item-id (pi-app-todos-snapshot app)) => '(5 3))
) ;let

(check-report)
