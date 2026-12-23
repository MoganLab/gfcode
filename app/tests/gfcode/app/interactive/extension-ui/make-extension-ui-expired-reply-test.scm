;; make-extension-ui
;; worker 等待型请求超时后向专用回答通道投入过期标记，
;; 前台处理迟到事件时跳过安装。
;;
;; 语法
;; ----
;; (make-extension-ui events answers custom-timeout-ms)
;;
;; 参数
;; ----
;; events：通往前台的事件通道；answers：默认回答通道；
;; custom-timeout-ms：等待回答超时毫秒数。
;;
;; 返回值
;; ----
;; 等待型请求超时返回 #f 并标记过期；
;; 前台 handle-extension-ui! 安装前非阻塞取出标记，过期则跳过安装，
;; 避免 worker 已放弃的请求遗留拦截输入的僵死对话框。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive app-events)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
) ;import

(check-set-mode! 'report-failed)

(define (request-select events answers results timeout-ms)
  (let ((ui (make-extension-ui events answers timeout-ms)))
    (chan-send! results ((cdr (assq 'select ui)) "choose" '("one" "two")) 1000)
  ) ;let
) ;define

;; worker 超时后迟到的等待型事件被前台跳过安装
(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (a msg) #t)
            ) ;make-pi-app
       ) ;app
       (events (pi-app-event-chan app))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (results (make-chan 2))
      ) ;
  (go (request-select events answers results 50))
  (check (chan-recv! results 2000 'missing) => #f)
  ;; 迟到的事件经前台轮询处理，过期标记使安装被跳过
  (pi-app-poll-events! app)
  (check-false (pi-app-active-selector app))
) ;let*

(check-report)
