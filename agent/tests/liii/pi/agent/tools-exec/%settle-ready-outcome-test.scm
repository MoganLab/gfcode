;; %settle-ready-outcome
;; ready 条目的落定段：发 tool_execution_end（UI）与扩展 tool_result /
;; tool_execution_end 桥，不发 toolResult 消息（提交由分发层统一触发）。
;; 与 %settle-entry 的 ready 分支等价，供并行 runner 的 settle 回调复用。
;;
;; 语法
;; ----
;; (%settle-ready-outcome entry outcome emit opt-config)
;;
;; 参数
;; ----
;; entry : list?，preflight 产出的 ready 条目（call/state/args/settled）。
;; outcome : pair?，(raw-res . duration-ms)，raw-res 为 pi-tool-result /
;;           pi-tool-result-message / alist；其他形状（字符串 / #f /
;;           vector 等）被归一化为错误 pi-tool-result（#259）。
;; emit : (or procedure? #f)，事件派发过程。
;; opt-config : list?，可含 emit-extension-event。
;;
;; 返回值
;; ----
;; pair?，(tool-msg . term?)：tool-msg 为 toolResult 消息（未提交），
;; term? 恒为 #f（执行结果不携带批次终止标记）。raw-res 形状非法时
;; 不抛异常，tool-msg 为 isError=#t 的可读错误消息。

(import (scheme base)
  (liii check)
  (liii string)
  (liii pi ai message)
  (liii pi ai tools result)
  (liii pi agent tools-exec)
) ;import

(check-set-mode! 'report-failed)

(define (make-ready id name)
  (let ((call (list (cons 'id id) (cons 'name name) (cons 'arguments '()))))
    (list (cons 'call call)
      (cons 'state 'ready)
      (cons 'args '())
      (cons 'settled #f)
    ) ;list
  ) ;let
) ;define

(define (make-recorder)
  (let ((events '()))
    (cons
      (lambda (ev-type . args) (set! events (cons (cons ev-type args) events)) #t)
      (lambda () (reverse events))
    ) ;cons
  ) ;let
) ;define

;; 1. 落定发 tool_execution_end（携结果与耗时），返回未提交的 toolResult
;;    消息；不发 message_start/message_end
(let* ((rec (make-recorder))
       (entry (make-ready "c1" "toolA"))
       (outcome (cons (pi-tool-result "hello" #f) 42))
       (settled (%settle-ready-outcome entry outcome (car rec) '()))
      ) ;
  (check (pi-tool-result-message-tool-call-id (car settled)) => "c1")
  (check (pi-tool-result-message-tool-name (car settled)) => "toolA")
  (check (pi-tool-result-message-is-error (car settled)) => #f)
  (check
    (pi-text-block-text (car (pi-tool-result-message-content (car settled))))
    =>
    "hello"
  ) ;check
  (check (cdr settled) => #f)
  (let ((evs ((cdr rec))))
    (check (map car evs) => '(tool_execution_end))
    (check (car (cdr (car evs))) => "c1")
    ;; end 事件末位携带耗时
    (check
      (list-ref (car evs) (- (length (car evs)) 1))
      =>
      42
    ) ;check
  ) ;let
) ;let*

;; 2. 扩展桥：opt-config 含 emit-extension-event 时依次发 tool_result 与
;;    tool_execution_end 扩展事件（携最终成功/失败状态）
(let* ((ui-rec (make-recorder))
       (ext-rec (make-recorder))
       (cfg (list (cons 'emit-extension-event (car ext-rec))))
       (entry (make-ready "c2" "toolB"))
       (outcome (cons (pi-tool-result "bad" #t) 0))
       (settled (%settle-ready-outcome entry outcome (car ui-rec) cfg))
      ) ;
  (check (pi-tool-result-message-is-error (car settled)) => #t)
  (check (map car ((cdr ext-rec))) => '(tool_result tool_execution_end))
  (check (map car ((cdr ui-rec))) => '(tool_execution_end))
) ;let*

;; 3. 与 %settle-entry 的 ready 分支等价（同输入同输出同事件）
(let* ((rec-a (make-recorder))
       (rec-b (make-recorder))
       (entry (make-ready "c3" "toolC"))
       (outcome (cons (pi-tool-result "same" #f) 7))
       (via-entry (%settle-entry entry outcome (car rec-a) '()))
       (via-ready (%settle-ready-outcome entry outcome (car rec-b) '()))
      ) ;
  (check (pi-tool-result-message-tool-call-id (car via-entry))
    =>
    (pi-tool-result-message-tool-call-id (car via-ready))
  ) ;check
  (check (cdr via-entry) => (cdr via-ready))
  (check (map car ((cdr rec-a))) => (map car ((cdr rec-b))))
) ;let*

;; 4. 非法返回值形状（#259）：裸字符串 / #f / vector 归一化为可读
;;    错误结果，不抛 type-error；end 事件携带归一化后的错误结果
(for-each
  (lambda (bad)
    (let* ((rec (make-recorder))
           (entry (make-ready "c4" "toolD"))
           (settled (%settle-ready-outcome entry (cons bad 0) (car rec) '()))
           (msg (car settled))
           (text (pi-text-block-text (car (pi-tool-result-message-content msg))))
           (ev (car ((cdr rec))))
          ) ;
      (check (pi-tool-result-message-is-error msg) => #t)
      (check-true (string-contains text "invalid result shape"))
      (check (map car ((cdr rec))) => '(tool_execution_end))
      ;; end 事件：(tool_execution_end id name raw-res is-err? duration)
      (check (list-ref ev 4) => #t)
      (check-true (pi-tool-result? (list-ref ev 3)))
      (check (pi-tool-result-is-error (list-ref ev 3)) => #t)
      (check (cdr settled) => #f)
    ) ;let*
  ) ;lambda
  (list "raw string" #f #(1 2) 42)
) ;for-each

;; 5. alist 结果（JSON 兼容形状）不受归一化影响：isError/content 照常提取
(let* ((entry (make-ready "c5" "toolE"))
       (raw
         (list
           (cons 'content (vector (list '(type . "text") '(text . "alist-ok"))))
           '(isError . #f)
         ) ;list
       ) ;raw
       (settled (%settle-ready-outcome entry (cons raw 0) #f '()))
      ) ;
  (check (pi-tool-result-message-is-error (car settled)) => #f)
  (check
    (pi-text-block-text (car (pi-tool-result-message-content (car settled))))
    =>
    "alist-ok"
  ) ;check
) ;let*

(check-report)
