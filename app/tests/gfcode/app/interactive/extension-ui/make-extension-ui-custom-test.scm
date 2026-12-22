;; make-extension-ui
;; 通用 custom UI 接口：经 extension_custom 事件与独立回答通道转发扩展组件请求。
;;
;; 语法
;; ----
;; (make-extension-ui events answers)
;; (make-extension-ui events answers custom-timeout-ms)
;;
;; 参数
;; ----
;; events：事件通道；answers：兼容旧调用的默认回答通道；
;; custom-timeout-ms：custom 请求等待回答的超时毫秒数，默认 300000。
;;
;; 返回值
;; ----
;; 关联表含 custom 项：调用 (custom factory-name args) 发送
;; (extension_custom id factory-name args reply) 事件并回传前台原始答案向量或 #f；
;; 超过 custom-timeout-ms 未收到回答时返回 #f（视为取消），不再无限等待。

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)

(define (request-custom events answers results timeout-ms)
  (let ((custom (cdr (assq 'custom (make-extension-ui events answers timeout-ms)))))
    (chan-send! results (custom "questionnaire" '((x))) 1000)
  ) ;let
) ;define

(let ((events (make-chan 4)) (answers (make-chan 1)) (results (make-chan 2)))
  (go (request-custom events answers results 1000))
  (let ((ev (chan-recv! events 1000 #f)))
    (check (car ev) => 'extension_custom)
    (check-true (string? (cadr ev)))
    (check (caddr ev) => "questionnaire")
    (check (cadddr ev) => '((x)))
    (check-true (chan? (list-ref ev 4)))
    (chan-send! (list-ref ev 4) #(0) 1000)
    (check (chan-recv! results 1000 'missing) => #(0))
  ) ;let

  ;; 前台取消时回传 #f
  (go (request-custom events answers results 1000))
  (let ((ev (chan-recv! events 1000 #f)))
    (chan-send! (list-ref ev 4) #f 1000)
    (check (chan-recv! results 1000 'missing) => #f)
  ) ;let

  ;; 无人回答超时：在指定超时后返回 #f，不永久挂起调用方
  (go (request-custom events answers results 20))
  (let* ((ev (chan-recv! events 1000 #f))
         (old-reply (list-ref ev 4))
        ) ;
    (check (chan-recv! results 1000 'missing) => #f)
    ;; 迟到回复只进入原请求通道，不污染下一次请求
    (chan-send! old-reply "late" 1000)
  ) ;let*
  (go (request-custom events answers results 1000))
  (let ((ev (chan-recv! events 1000 #f)))
    (chan-send! (list-ref ev 4) #(1) 1000)
    (check (chan-recv! results 1000 'missing) => #(1))
  ) ;let
) ;let

(check-report)
