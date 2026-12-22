;; headless-login-cursor-position
;; 根据授权链接折行数和当前输入框定位光标。
;;
;; 语法
;; ----
;; (headless-login-cursor-position comp width)
;;
;; 参数
;; ----
;; comp 为专用登录表单，width 为终端列数。
;;
;; 返回值
;; ----
;; 从零开始的 (行 列)，长输入时列坐标不超过末列。
(import (scheme base)
  (liii check)
  (liii string)
  (liii tui)
  (gfcode app interactive headless-login)
) ;import
(check-set-mode! 'report-failed)

(define (ignore . args)
  #f
) ;define

(define comp
  (make-headless-login "id"
    (lambda () (make-string 175 #\a))
    ignore
    ignore
    ignore
    ignore
  ) ;make-headless-login
) ;define
(headless-login-ready! comp)

(define (check-field! width label)
  (let* ((pos (headless-login-cursor-position comp width))
         (line (list-ref (component-render comp width) (car pos)))
        ) ;
    (check-true (string-starts? line label))
    (check (cadr pos) => (display-width line))
  ) ;let*
) ;define
(for-each (lambda (width) (check-field! width "授权回执")) '(42 80 120))
(component-handle-input comp 'tab)
(component-handle-input comp "ab")
(check-field! 80 "code")
(component-handle-input comp 'tab)
(component-handle-input comp (make-string 128 #\b))
(check-field! 42 "state")
(check (cadr (headless-login-cursor-position comp 42)) => 41)

(check-report)
