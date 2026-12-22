;; make-extension-custom-request
;; 构造通用 custom UI 请求记录，字段按 ID、工厂名、参数与回复通道访问。
;;
;; 语法
;; ----
;; (make-extension-custom-request id factory-name :args list :reply chan)
;;
;; 参数
;; ----
;; id : any，请求标识。
;; factory-name : string，命名组件工厂名。
;; args : list，可序列化参数，缺省为 '()。
;; reply : channel 或 #f，前台结算后回传结果。
;;
;; 返回值
;; ----
;; extension-custom-request
;; 新建的请求记录。

(import (scheme base)
  (liii go)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(let* ((reply (make-chan 1))
       (req (make-extension-custom-request
              "id-1"
              "questionnaire"
              :args #(((("id" . "x") ("prompt" . "?"))))
              :reply reply
            ) ;make-extension-custom-request
       )
      ) ;
  (check-true (extension-custom-request? req))
  (check (extension-custom-request-id req) => "id-1")
  (check (extension-custom-request-factory-name req) => "questionnaire")
  (check (vector? (extension-custom-request-args req)) => #t)
  (check (extension-custom-request-reply req) => reply)
) ;let*

;; 缺省值
(let ((req (make-extension-custom-request "id-2" "demo")))
  (check (extension-custom-request-args req) => '())
  (check-false (extension-custom-request-reply req))
) ;let

;; 响应记录
(let ((res (make-extension-custom-response "id-1" :value #(0))))
  (check-true (extension-custom-response? res))
  (check (extension-custom-response-id res) => "id-1")
  (check (extension-custom-response-value res) => #(0))
) ;let

(check-report)
