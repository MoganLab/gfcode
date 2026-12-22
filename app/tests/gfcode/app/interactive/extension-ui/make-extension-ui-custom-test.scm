;; make-extension-ui
;; 通用 custom UI 接口：经 extension_custom 事件与回答通道转发扩展组件请求。
;;
;; 语法
;; ----
;; (make-extension-ui events answers)
;;
;; 参数
;; ----
;; events：事件通道；answers：回答通道。
;;
;; 返回值
;; ----
;; 关联表含 custom 项：调用 (custom factory-name args) 发送
;; (extension_custom id factory-name args) 事件并回传前台原始答案向量或 #f。

(import (scheme base)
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

(check-report)
