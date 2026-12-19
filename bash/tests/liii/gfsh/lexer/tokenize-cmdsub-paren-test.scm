;; tokenize-bash
;; 词内 $() 跳读的括号配对：引号内、转义的括号不参与配对。
;;
;; 语法
;; ----
;; (tokenize-bash text)
;;
;; 参数
;; ----
;; text : string?
;; bash 源码字符串。
;;
;; 返回值
;; -----
;; list?
;; token 列表，每个 token 为 (list type value)。词内 $() 整体保留
;; 在 WORD 文本中，引号内的 ( ) 不得导致跳读吞掉外层 ')'。

(import (scheme base) (liii check) (liii gfsh lexer))

(check-set-mode! 'report-failed)

;; 双引号内的 ( 在 $() 跳读中不计深：整个 $(...) 留在词内，
;; 后续参数正常断词
(check (tokenize-bash "grep $(grep \"define (foo\" x) y")
  =>
  '((WORD "grep") (WORD "$(grep \"define (foo\" x)") (WORD "y"))
) ;check
;; 双引号内的 ) 不提前结束 $() 跳读
(check (tokenize-bash "echo $(grep \")foo\" x) y")
  =>
  '((WORD "echo") (WORD "$(grep \")foo\" x)") (WORD "y"))
) ;check
;; 单引号内的 ( 同样不参与配对
(check (tokenize-bash "echo $(echo 'a(b') y")
  =>
  '((WORD "echo") (WORD "$(echo 'a(b')") (WORD "y"))
) ;check
;; 闭合 ')' 恰在文本末尾：跳读不得越过词尾（len 边界回归）
(check (tokenize-bash "echo $(echo a;b)")
  =>
  '((WORD "echo") (WORD "$(echo a;b)"))
) ;check
;; 双引号内嵌套 $() 递归配对，外层词不被内层 ')' 截断
(check (tokenize-bash "echo \"$(grep \"(x\" f)\" y")
  =>
  '((WORD "echo") (STRING "$(grep \"(x\" f)") (WORD "y"))
) ;check

(check (tokenize-bash "printf \"$(cat <<'EOF'\n) \"\nEOF\n)\" tail")
  =>
  '((WORD "printf") (STRING "$(cat <<'EOF'\n) \"\nEOF\n)") (WORD "tail"))
) ;check

(check-report)
