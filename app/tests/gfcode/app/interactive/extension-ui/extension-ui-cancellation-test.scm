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
;; 全部断言通过。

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
          (list 'ok ((cdr (assq 'select ui)) "c" '("a") '((timeout . #f))))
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

;; pi-abort 后无限等待在轮询周期内感知并终止
(let* ((abort-ch (make-chan 4)) (events (make-chan 4)) (results (make-chan 4)))
  (go (request-abort-ui events (make-chan 1) results abort-ch))
  (check-true (pair? (chan-recv! events 1000 #f)))
  (chan-send! abort-ch 'abort 1000)
  (check (chan-recv! results 2000 'missing) => '(err extension-ui-cancelled))
) ;let*

(check-report)
