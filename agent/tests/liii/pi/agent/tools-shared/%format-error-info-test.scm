;; %format-error-info
;; 将异常 info 格式化为可读文本：递归拆包 (error 'tag "msg") 的嵌套
;; info；s7 原生错误的（格式串 . 参数）用 format 插值；插值失败或
;; 无字符串时退回 object->string，保证格式化本身不抛异常。
;;
;; 语法
;; ----
;; (%format-error-info info)
;;
;; 参数
;; ----
;; info : list?，catch 收到的异常 info（(error 'tag "msg") 的 info
;;        为 (("msg"))；s7 原生错误为（格式串 . 参数））。
;;
;; 返回值
;; ----
;; string?，可读的错误文本。空 info 返回 "An error occurred"；
;; 拆包后为带参数的格式串时返回插值结果；无法插值时返回
;; object->string 的兜底表示，不向外抛异常。

(import (scheme base) (liii check) (liii string) (liii pi agent tools-shared))

(check-set-mode! 'report-failed)

;; 1. 空 info：兜底文案
(check (%format-error-info '()) => "An error occurred")

;; 2. (error 'boom "msg") 的 info：递归拆包取字符串
(check (%format-error-info '(("tool exploded"))) => "tool exploded")
(check
  (%format-error-info '((("nested msg"))))
  =>
  "nested msg"
) ;check

;; 3. 纯字符串且无参数：原样返回
(check (%format-error-info '("plain message")) => "plain message")

;; 4. 带参数的格式串：插值（s7 原生 type-error 的 info 形状）
(check (%format-error-info '("~A ~:D argument, ~S, is ~A but should be ~A" assoc
                             2 "foo" "a string" "an association list")
       ) ;%format-error-info
  =>
  "assoc second argument, \"foo\", is a string but should be an association list"
) ;check

;; 5. 实际 catch 到的 (error 'boom ...)：拆包后拿到原始消息
(check (catch #t
         (lambda () (error 'boom "tool exploded"))
         (lambda (tag . info) (%format-error-info info))
       ) ;catch
  =>
  "tool exploded"
) ;check

;; 6. 实际 catch 到的 s7 type-error：插值出可读消息（非原始格式串）
(let ((text (catch #t
              (lambda () (assoc 'isError "foo"))
              (lambda (tag . info) (%format-error-info info))
            ) ;catch
      ) ;text
     ) ;
  (check-true (string-contains text "assoc"))
  (check-true (string-contains text "association list"))
  (check-false (string-contains text "~A"))
) ;let

;; 7. 无法插值（未知格式指令）：退回 object->string，不抛异常
(let ((text (%format-error-info '("~Q bad directive" 1))))
  (check-true (string? text))
  (check-true (string-contains text "~Q bad directive"))
) ;let

;; 8. 非字符串首元素且非 pair：object->string 兜底
(check (%format-error-info '(42)) => "(42)")

(check-report)
