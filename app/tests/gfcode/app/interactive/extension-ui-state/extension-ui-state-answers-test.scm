;; extension-ui-state-answers
;; 返回构造时传入的回答通道。
;;
;; 语法
;; ----
;; (extension-ui-state-answers state)
;;
;; 参数
;; ----
;; state : extension-ui-state?
;;
;; 返回值
;; ----
;; channel 回答通道，与构造时传入的通道恒等。

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (check (extension-ui-state-answers state) => answers)
) ;let*

(check-report)
