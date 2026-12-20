;; %markdown-document-rows
;; 使用独立的 Markdown 行流收集文档正文，不丢弃块间空行或为末行添加占位行。
;;
;; 语法
;; ----
;; (%markdown-document-rows lines)
;;
;; 参数
;; ----
;; lines：按行拆分的 Markdown 字符串列表，不含换行符。
;;
;; 返回值
;; ----
;; 逻辑行列表，行首为清理过的文本，其余为按字节标记的样式。语法定义加载或解析失败时抛错。

(import (scheme base)
  (liii check)
  (liii list)
  (gfcode view markdown)
  (gfcode view ansi-lines)
) ;import
(check-set-mode! 'report-failed)

(check (%markdown-document-rows '()) => '())
(let* ((lines '("" "# 标题" "" "" "```scheme" "(+ 1" "" "  2)" "```" ""
                "## End" ""))
       (rows (%markdown-document-rows lines))
      ) ;
  (check-true (%markdown-rows? rows))
  (check (map car rows) => lines)
  (check (caddr (cadr (cadr rows))) => "Heading1")
  (check (caddr (last (list-ref rows 5))) => "Number")
) ;let*

(let* ((lines (append '("```md" "|a|b|" "|---|---|" "|1|2|" "```" "")
                '("|a|b|" "|---|---|" "|1|2|")
              ) ;append
       ) ;lines
       (rows (%markdown-document-rows lines))
      ) ;
  (check (map car (take rows 6)) => (take lines 6))
  (check (car (last rows)) => "| 1   | 2   |")
) ;let*

(let* ((lines (append (make-list 140 "") (list (make-string 17000 #\x) "# End")))
       (rows (%markdown-document-rows lines))
      ) ;
  (check (map car rows) => lines)
  (check (last rows) => '("# End" (0 5 "Heading1")))
) ;let*

(check-report)
