;; make-responses-stream-state
;; 创建 OpenAI Responses 流状态记录，保存流式过程中的消息块、文本、用量与停止状态。
;;
;; 语法
;; ----
;; (make-responses-stream-state [blocks [last-text [usage [stop-reason [error-message [tools [last-reasoning]]]]]]])
;;
;; 参数
;; ----
;; blocks : list
;; 已完成的消息块列表；可选参数，默认 '()。
;; last-text : string | #f
;; 当前正在累积的文本；可选参数，默认 #f。
;; usage : alist
;; 内部 usage alist；可选参数，默认 '()。
;; stop-reason : string | #f
;; 停止原因；可选参数，默认 "stop"。
;; error-message : string | #f
;; 错误描述信息；可选参数，默认 #f。
;; tools : list
;; 正在拼接的工具调用关联表；可选参数，默认 '()。
;; last-reasoning : string | #f
;; 当前正在累积的思考内容；可选参数，默认 #f。
;;
;; 返回值
;; ----
;; responses-stream-state
;; 流状态记录。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

;; 零参调用时使用全部默认字段
(let ((state (make-responses-stream-state)))
  (check (responses-stream-state? state) => #t)
  (check (responses-stream-state-blocks state) => '())
  (check (responses-stream-state-last-text state) => #f)
  (check (responses-stream-state-usage state) => '())
  (check (responses-stream-state-stop-reason state) => "stop")
  (check (responses-stream-state-error-message state) => #f)
  (check (responses-stream-state-tools state) => '())
  (check (responses-stream-state-last-reasoning state) => #f)
) ;let

;; 位置参数按声明顺序填充
(let ((state (make-responses-stream-state '(blk-a)
               "partial"
               (list (cons 'input 1))
               "length"
               "err-a"
               '(tc-a)
               "thinking..."
             ) ;make-responses-stream-state
      ) ;state
     ) ;
  (check (responses-stream-state-blocks state) => '(blk-a))
  (check (responses-stream-state-last-text state) => "partial")
  (check (responses-stream-state-usage state) => (list (cons 'input 1)))
  (check (responses-stream-state-stop-reason state) => "length")
  (check (responses-stream-state-error-message state) => "err-a")
  (check (responses-stream-state-tools state) => '(tc-a))
  (check (responses-stream-state-last-reasoning state) => "thinking...")
) ;let

;; 关键字参数只覆盖指定字段，其余保持默认
(let ((state (make-responses-stream-state :stop-reason "toolUse" :blocks '(blk))))
  (check (responses-stream-state-blocks state) => '(blk))
  (check (responses-stream-state-stop-reason state) => "toolUse")
  (check (responses-stream-state-last-text state) => #f)
) ;let

(check-report)
