;; file-render-lines-from-name
;; 根据 filename 选择渲染器：Markdown 复用 Markdown 渲染器；其余文件按 highlight
;; 自动高亮或回退纯文本，返回按终端宽度折行的布局过程。
;;
;; 语法
;; ----
;; (file-render-lines-from-name filename lines standalone?)
;;
;; 参数
;; ----
;; filename : string
;; 文件名，用于匹配语法。
;; lines : (list string ...)
;; 原文行列表。
;; standalone? : boolean
;; 是否独立阅读模式，影响 Markdown 表格折行。
;;
;; 返回值
;; ----
;; (width -> (list string ...))
;; 接受终端宽度、返回渲染并折行后行列表的过程。

(import (scheme base)
  (liii check)
  (liii string)
  (liii tui text-width)
  (gfcode view preview)
) ;import
(check-set-mode! 'report-failed)

;; Markdown 文件：标题使用主题色（经 Markdown 渲染器）。
(let ((layout (file-render-lines-from-name "a.md" '("# Heading") #t)))
  (check (strip-ansi (car (layout 80))) => "# Heading")
  (check-true (string-contains? (car (layout 80)) "\x1b;["))
) ;let

;; 未知扩展名：纯文本，无 ANSI 颜色码。
(let ((layout (file-render-lines-from-name "notes.xyz" '("plain text") #t)))
  (check (car (layout 80)) => "plain text")
  (check-false (string-contains? (car (layout 80)) "\x1b;["))
) ;let

;; Scheme 文件：highlight 高亮，含 ANSI 转义。
(let ((layout (file-render-lines-from-name "code.scm" '("(define x 1)") #t)))
  (check-true (string-contains? (car (layout 80)) "\x1b;["))
) ;let

(check-report)
