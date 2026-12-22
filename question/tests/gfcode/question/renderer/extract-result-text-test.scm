;; extract-result-text
;; 从多种工具结果结构中提取纯文本内容。
;;
;; 语法
;; ----
;; (extract-result-text res)
;;
;; 参数
;; ----
;; res : any? 工具结果（字符串、向量、alist 或内容块）。
;;
;; 返回值
;; ----
;; string? 提取出的纯文本内容；缺内容时返回空串。

(import (scheme base) (liii check) (gfcode question renderer))

(check-set-mode! 'report-failed)

(check (extract-result-text "plain") => "plain")
(check (extract-result-text '((text . "hi"))) => "hi")
(check (extract-result-text (list (cons 'content #(((type . "text") (text . "body")))))
       ) ;extract-result-text
  =>
  "body"
) ;check
(check (extract-result-text #()) => "")

(check-report)
