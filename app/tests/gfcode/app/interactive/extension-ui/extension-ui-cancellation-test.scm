;; extension-ui 取消感知与关闭 dismiss 区分
;; 验证无限等待感知 abort 与关闭 dismiss，普通 Esc 仍返回 #f。
;;
;; 语法
;; ----
;; 直接运行本测试文件。
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 请求派发前已中止则不产生事件。派发后中止关闭本次回答通道，前台不再展示该请求。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../guard" "../question")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii pi ai abort)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
) ;import

(check-set-mode! 'report-failed)

(define (request-ui events answers results timeout-ms)
  (let ((ui (make-extension-ui events answers timeout-ms)))
    (catch #t
      (lambda ()
        (chan-send! results
          (list 'ok
            (if timeout-ms
             ((cdr (assq 'select ui)) "choose" '("one"))
             ((cdr (assq 'select ui)) "choose" '("one") '((timeout . #f)))
            ) ;if
          ) ;list
          1000
        ) ;chan-send!
      ) ;lambda
      (lambda (tag . args) (chan-send! results (list 'err tag) 1000))
    ) ;catch
  ) ;let
) ;define

(define (request-abort-ui events answers results abort-ch)
  (pi-abort-arm-chan! abort-ch #f)
  (let ((ui (make-extension-ui events answers 20)))
    (catch #t
      (lambda ()
        (chan-send! results
          (list 'ok ((cdr (assq 'preview ui)) "Code Review" '("body") '((timeout
                                                                          . #f))))
          1000
        ) ;chan-send!
      ) ;lambda
      (lambda (tag . args) (chan-send! results (list 'err tag) 1000))
    ) ;catch
  ) ;let
  (pi-abort-reset!)
) ;define

;; 普通回复 #f（Esc）原样返回 #f，不抛取消异常
(let ((events (make-chan 4)) (answers (make-chan 1)) (results (make-chan 4)))
  (go (request-ui events answers results #f))
  (let ((ev (chan-recv! events 1000 #f)))
    (chan-send! (list-ref ev (- (length ev) 1)) #f 1000)
    (check (chan-recv! results 1000 'missing) => '(ok #f))
  ) ;let
) ;let

;; 关闭 dismiss 触发 extension-ui-cancelled 终止请求
(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (app msg) #t)
            ) ;make-pi-app
       ) ;app
       (events (make-chan 4))
       (answers (make-chan 1))
       (results (make-chan 4))
      ) ;
  (go (request-ui events answers results #f))
  (let* ((ev (chan-recv! events 1000 #f)) (reply (list-ref ev 5)))
    (handle-extension-ui! app
      'select
      "t"
      '("a")
      reply
      '((escape-hint . "Esc back"))
    ) ;handle-extension-ui!
    (check (dismiss-extension-ui-requests! app) => #t)
    (check (chan-recv! results 1000 'missing) => '(err extension-ui-cancelled))
  ) ;let*
) ;let*

;; 有限超时到期返回 #f
(let ((events (make-chan 4)) (answers (make-chan 1)) (results (make-chan 4)))
  (go (request-ui events answers results 20))
  (check-true (pair? (chan-recv! events 1000 #f)))
  (check (chan-recv! results 1000 'missing) => '(ok #f))
) ;let

(let ((events (make-chan 4)) (abort-ch (make-chan 1)))
  (pi-abort-arm-chan! abort-ch)
  (chan-send! abort-ch 'abort 0)
  (let ((ui (make-extension-ui events (make-chan 1) 20)))
    (check-catch 'extension-ui-cancelled
     ((cdr (assq 'preview ui)) "Code Review" '("body"))
    ) ;check-catch
    (check-catch 'extension-ui-cancelled ((cdr (assq 'custom ui)) "dialog" '()))
    (check (chan-try-recv! events 'empty) => 'empty)
  ) ;let
  (pi-abort-reset!)
) ;let

(define (check-abort stage)
  (let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
         (events (pi-app-event-chan app))
         (abort-ch (make-chan 1))
         (results (make-chan 1))
         (other (make-chan 1))
        ) ;
    (when (eq? stage 'queued)
      (handle-extension-ui! app 'select "other" '("x") other)
    ) ;when
    (go (request-abort-ui events (make-chan 1) results abort-ch))
    (let ((ev (chan-recv! events 2000 #f)) (foreground (pi-app-active-selector app)))
      (check (car ev) => 'extension_ui)
      (unless (eq? stage 'late)
        (apply handle-extension-ui! app (cdr ev))
        (check-true (and (pi-app-active-selector app) #t))
      ) ;unless
      (chan-send! abort-ch 'abort 0)
      (check (chan-recv! results 2000 'missing) => '(err extension-ui-cancelled))
      (check-true (chan-closed? (list-ref ev 5)))
      (when (eq? stage 'late)
        (apply handle-extension-ui! app (cdr ev))
        (check (pi-app-active-selector app) => #f)
      ) ;when
      (pi-app-poll-events! app)
      (when (eq? stage 'queued)
        (check-true (eq? foreground (pi-app-active-selector app)))
        (pi-app-handle-input! app 'enter)
        (check (chan-try-recv! other 'missing) => "x")
      ) ;when
      (check (pi-app-active-selector app) => #f)
    ) ;let
  ) ;let*
) ;define

(for-each check-abort '(late queued active))

(check-report)
