;; pi-app-open-todos!
;; 前台直接打开完整 Todo 清单预览，支持滚动、翻页、缩放以及 Enter/Esc 返回。
;;
;; 语法
;; ----
;; (pi-app-open-todos! app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例（须已存在有效 Todo 快照）。
;;
;; 返回值
;; ----
;; 有有效快照时返回 #t 并激活预览；无有效快照时返回 #f。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan" "../guard")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii go)
  (liii list)
  (liii string)
  (liii tui)
  (liii tui text-width)
  (liii pi agent queue)
  (gfcode view theme)
  (gfcode app interactive app)
  (gfcode app interactive render)
  (gfcode app interactive state)
  (gfcode app interactive app-todos)
) ;import
(check-set-mode! 'report-failed)

(define (strip s)
  (strip-ansi s)
) ;define

(let ((vt (make-virtual-terminal :width 80 :height 24)) (app #f))
  (set! app (make-pi-app :terminal vt))
  (check-false (pi-app-open-todos! app))
  (let ((entries
          (map
            (lambda (n)
              (list (cons 'id n)
                (cons 'title
                  (if (= n 5) (make-string 40 #\长) (string-append "任务 " (number->string n)))
                ) ;cons
                (cons 'status (if (= n 3) 'in-progress 'pending))
                (cons 'description (if (= n 5) (make-string 45 #\详) #f))
              ) ;list
            ) ;lambda
            (iota 30 1)
          ) ;map
        ) ;entries
       ) ;
    (pi-app-sync-todos-snapshot! app entries)
    (pi-queue-set-busy! (pi-app-queue app))
    (check (pi-app-open-todos! app) => #t)
    (check-true (pi-app-todos-active? app))
    (let-values (((frame _) (pi-app-frame-lines app)))
      (let ((lines (map strip frame)))
        (check (length lines) => 24)
        (check-true (any (lambda (l) (string-contains? l "#1")) lines))
        (check-false (any (lambda (l) (string-contains? l "#30")) lines))
        ;; 长中文标题不截断，后续行仍包含尾部字符
        (check-true (any (lambda (l) (string-contains? l "长长")) lines))
        (check-true
          (every (lambda (l) (<= (display-width l) 80)) lines)
        ) ;check-true
      ) ;let
    ) ;let-values
    ;; 翻页与滚动
    (pi-app-handle-input! app 'page-down)
    (pi-app-handle-input! app 'page-down)
    (pi-app-handle-input! app 'end)
    (let ((after-page (map strip (component-render (pi-app-active-selector app) 80))))
      (check-false (any (lambda (l) (string-contains? l "#1 ")) after-page))
      (check-true (any (lambda (l) (string-contains? l "#30")) after-page))
    ) ;let
    (pi-app-handle-input! app 'page-up)
    ;; 终端缩放：行数仍等于新高度且所有行不超宽
    (virtual-terminal-resize! vt 40 20)
    (let-values (((narrow _) (pi-app-frame-lines app)))
      (check (length narrow) => 20)
      (check-true
        (every (lambda (l) (<= (display-width l) 40)) narrow)
      ) ;check-true
    ) ;let-values
    (virtual-terminal-resize! vt 80 24)
    ;; Esc 返回对话，不中止后台任务
    (pi-app-handle-input! app 'escape)
    (check-false (pi-app-todos-active? app))
    (check-true (pi-queue-busy? (pi-app-queue app)))
    (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
    (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
    ;; 再次打开后 Enter 返回
    (check-true (pi-app-open-todos! app))
    (pi-app-handle-input! app 'enter)
    (check-false (pi-app-todos-active? app))
    (check-true (pi-queue-busy? (pi-app-queue app)))
  ) ;let
) ;let

(check-report)
