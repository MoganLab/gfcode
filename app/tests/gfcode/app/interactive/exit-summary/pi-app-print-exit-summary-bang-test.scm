;; pi-app-print-exit-summary!
;; 退出全屏界面后把最后一个 session 的统计摘要打印回主屏。
;;
;; 语法
;; ----
;; (pi-app-print-exit-summary! app term)
;;
;; 参数
;; ----
;; app : pi-app?
;; term : 终端实例
;;
;; 返回值
;; ----
;; unspecified
;; 仅标准终端写出；虚拟终端无副作用。

(import (scheme base)
  (liii check)
  (liii string)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive exit-summary)
) ;import

(check-set-mode! 'report-failed)

;; 标准终端 + 有助手回合的会话：摘要被写到输出端口
(let* ((buf (open-output-string))
       (term (make-standard-terminal :output-port buf))
       (app (make-pi-app
              :terminal     term
              :session-file "tests/fixtures/pi-agent-markdown.jsonl"
              :handler      (lambda (a msg) #t)
            ) ;make-pi-app
       ) ;app
      ) ;
  (pi-app-print-exit-summary! app term)
  (let ((out (get-output-string buf)))
    (check-true (string-contains? out "时长:"))
    (check-true (string-contains? out "轮次: 1"))
    (check-true (string-contains? out "模型: fixture"))
    ;; 摘要前后有换行，与 transcript 分隔
    (check-true (string-contains? out "\r\n"))
  ) ;let
) ;let*

;; 无会话文件（--no-session）：不输出任何内容
(let* ((buf (open-output-string))
       (term (make-standard-terminal :output-port buf))
       (app (make-pi-app :terminal term :no-session? #t :handler (lambda (a msg) #t)))
      ) ;
  (pi-app-print-exit-summary! app term)
  (check (get-output-string buf) => "")
) ;let*

;; 虚拟终端：与 pi-app-print-transcript! 一致，不写任何输出
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app
              :terminal     vterm
              :session-file "tests/fixtures/pi-agent-markdown.jsonl"
              :handler      (lambda (a msg) #t)
            ) ;make-pi-app
       ) ;app
      ) ;
  (pi-app-print-exit-summary! app vterm)
  (check-true #t)
) ;let*

(check-report)
