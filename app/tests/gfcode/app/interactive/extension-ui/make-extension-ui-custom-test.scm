;; make-extension-ui
;; 通用 custom UI 接口：经 extension_custom 事件与回答通道转发扩展组件请求。
;;
;; 语法
;; ----
;; (make-extension-ui events answers)
;; (make-extension-ui events answers custom-timeout-ms)
;;
;; 参数
;; ----
;; events：事件通道；answers：回答通道；
;; custom-timeout-ms：custom 请求等待回答的超时毫秒数，默认 300000。
;;
;; 返回值
;; ----
;; 关联表含 custom 项：调用 (custom factory-name args) 发送
;; (extension_custom id factory-name args) 事件并回传前台原始答案向量或 #f；
;; 超过 custom-timeout-ms 未收到回答时返回 #f（视为取消），不再无限等待。

(import (scheme base)
  (scheme time)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)

;; custom 分发转发 (id factory-name args) 并返回前台回传的原始答案
(let* ((events (make-chan 2))
       (answers (make-chan 1))
       (ui (make-extension-ui events answers))
       (custom (cdr (assq 'custom ui)))
      ) ;
  (check-true (procedure? custom))
  (chan-send! answers #(0) 100)
  (check (custom "questionnaire" '((x))) => #(0))
  (let ((ev (chan-recv! events)))
    (check (car ev) => 'extension_custom)
    (check-true (string? (cadr ev)))
    (check (caddr ev) => "questionnaire")
    (check (cadddr ev) => '((x)))
  ) ;let
) ;let*

;; 前台取消时回传 #f
(let* ((events (make-chan 2))
       (answers (make-chan 1))
       (ui (make-extension-ui events answers))
       (custom (cdr (assq 'custom ui)))
      ) ;
  (chan-send! answers #f 100)
  (check (custom "questionnaire" '()) => #f)
) ;let*

;; 无人回答超时：在指定超时后返回 #f，不永久挂起调用方
(let* ((events (make-chan 2))
       (answers (make-chan 1))
       (ui (make-extension-ui events answers 50))
       (custom (cdr (assq 'custom ui)))
      ) ;
  (let ((start (current-jiffy)))
    (check (custom "questionnaire" '()) => #f)
    (check-true (< (- (current-jiffy) start) (* 5 (jiffies-per-second))))
  ) ;let
  (let ((ev (chan-recv! events 1000 #f)))
    (check (car ev) => 'extension_custom)
  ) ;let
) ;let*

(check-report)
