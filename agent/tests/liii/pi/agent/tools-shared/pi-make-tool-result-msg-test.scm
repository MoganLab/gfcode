;; pi-make-tool-result-msg
;; 根据工具调用 ID、名称、内容与错误标识构造标准的 toolResult 消息对象。
;;
;; 语法
;; ----
;; (pi-make-tool-result-msg id name content is-err (details #f))
;;
;; 参数
;; ----
;; id : string?，对应工具调用的唯一标识 ID。
;; name : string?，工具名称（如 "bash"）。
;; content : any?，工具输出内容：字符串、块列表 / 向量、单个块对象 alist
;;       （如 ((type . "text") (text . "hi"))）或字符串列表均可；非 alist 的
;;       pair（如 (1 2)、("a" "b")）逐元素归一化，不抛 type-error。
;; is-err : any?，是否执行失败报错。
;; details : any?，可选的附加详情，默认 #f。
;;
;; 返回值
;; ----
;; pi-tool-result-message?，构造出的 toolResult 消息 record 对象；content
;; 归一化为块列表（字符串转文本块、alist 转对应块）。

(import (scheme base)
  (liii check)
  (liii pi ai message)
  (liii pi agent tools-shared)
) ;import

(check-set-mode! 'report-failed)

;; 1. 构造成功的工具结果消息
(let ((msg (pi-make-tool-result-msg "call_1" "bash" "file.txt\n" #f)))
  (check-true (pi-tool-result-message? msg))
  (check (pi-tool-result-message-tool-call-id msg) => "call_1")
  (check (pi-tool-result-message-tool-name msg) => "bash")
  (check (pi-tool-result-message-is-error msg) => #f)
  (let ((content (pi-tool-result-message-content msg)))
    (check-true (pair? content))
    (check (pi-text-block-text (car content)) => "file.txt\n")
  ) ;let
) ;let

;; 2. 构造失败报错的工具结果消息
(let ((msg (pi-make-tool-result-msg "call_2" "read" "file not found" #t)))
  (check-true (pi-tool-result-message? msg))
  (check (pi-tool-result-message-is-error msg) => #t)
  (check (pi-text-block-text (car (pi-tool-result-message-content msg)))
    =>
    "file not found"
  ) ;check
) ;let

;; 3. 块列表 content：原样保留各块
(let ((msg (pi-make-tool-result-msg "call_3"
             "bash"
             (list (pi-text-block "a") (pi-text-block "b"))
             #f
           ) ;pi-make-tool-result-msg
      ) ;msg
     ) ;
  (let ((content (pi-tool-result-message-content msg)))
    (check (length content) => 2)
    (check (pi-text-block-text (car content)) => "a")
    (check (pi-text-block-text (cadr content)) => "b")
  ) ;let
) ;let

;; 4. 字符串列表 content（#259：非 alist 的 pair）：逐元素转文本块，
;;    不再把整个列表交给 assoc 抛 type-error
(let ((msg (pi-make-tool-result-msg "call_4" "bash" '("hello" "world") #f)))
  (let ((content (pi-tool-result-message-content msg)))
    (check (length content) => 2)
    (check-true (pi-text-block? (car content)))
    (check (pi-text-block-text (car content)) => "hello")
    (check (pi-text-block-text (cadr content)) => "world")
  ) ;let
) ;let

;; 5. 单个块对象 alist content：整体转一个块
(let ((msg (pi-make-tool-result-msg "call_5" "bash" '((type . "text")
                                                      (text . "hi")) #f)
      ) ;msg
     ) ;
  (let ((content (pi-tool-result-message-content msg)))
    (check (length content) => 1)
    (check (pi-text-block-text (car content)) => "hi")
  ) ;let
) ;let

;; 6. 向量 content：逐元素归一化
(let ((msg (pi-make-tool-result-msg "call_6" "bash" (vector (pi-text-block "v1") "v2") #f)
      ) ;msg
     ) ;
  (let ((content (pi-tool-result-message-content msg)))
    (check (length content) => 2)
    (check (pi-text-block-text (car content)) => "v1")
    (check (pi-text-block-text (cadr content)) => "v2")
  ) ;let
) ;let

;; 7. 非 alist 的 pair content：不抛异常
(check-true
  (pair? (pi-tool-result-message-content (pi-make-tool-result-msg "call_7" "bash" '(1
                                                                                    2) #f)
         ) ;pi-tool-result-message-content
  ) ;pair?
) ;check-true

;; 8. details 可选参数
(check
  (pi-tool-result-message-details (pi-make-tool-result-msg "call_8" "bash" "x" #f '((k
                                                                                      . 1)))
  ) ;pi-tool-result-message-details
  =>
  '((k . 1))
) ;check

(check-report)
