;; %tool-card-abort!
;; 将 pending 工具卡片结算为中断错误，保留卡片已有的输出与时长信息。
;;
;; 语法
;; ----
;; (%tool-card-abort! card)
;;
;; 参数
;; ----
;; card : tool-card-component?
;; 工具卡片组件。
;;
;; 返回值
;; ------
;; unspecified
;; 更新卡片状态并触发完成回调，返回值未指定。

(import (scheme base)
  (liii check)
  (liii string)
  (liii tui)
  (gfcode app interactive views tool-card)
) ;import

(check-set-mode! 'report-failed)

(let ((card (make-tool-card "bash" '(("command" . "sleep 5")) 'pending))
      (calls 0)
     ) ;
  (tool-card-set-output! card "partial output")
  (%tool-card-set-on-complete! card (lambda (c) (set! calls (+ calls 1))))
  (%tool-card-abort! card)
  (check-false (tool-card-pending-bash? card))
  (check calls => 1)
  (let ((lines (string-join (map strip-ansi (component-render card 80)) "\n")))
    (check-true (string-contains? lines "partial output"))
    (check-false (string-contains? lines "Elapsed"))
  ) ;let
  ;; 重复中断不再触发完成回调
  (%tool-card-abort! card)
  (check calls => 1)
) ;let

(check-report)
