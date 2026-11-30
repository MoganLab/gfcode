;; tokenize-bash
;; 将 bash 文本分词为 token 流。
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
;; token 列表，每个 token 为 (list type value)。

(import (scheme base) (liii check) (liii gfsh lexer))

(check-set-mode! 'report-failed)

;; 基础单词与引号
(check (tokenize-bash "echo hello world")
  =>
  '((WORD "echo") (WORD "hello") (WORD "world"))
) ;check
(check (tokenize-bash "echo \"hello world\"")
  =>
  '((WORD "echo") (STRING "hello world"))
) ;check
(check (tokenize-bash "echo 'hello world'")
  =>
  '((WORD "echo") (SQUOTE "hello world"))
) ;check

;; 运算符与重定向
(check (tokenize-bash "A && B || C | D")
  =>
  '((WORD "A") (AND "&&") (WORD "B") (OR "||") (WORD "C") (PIPE "|") (WORD "D"))
) ;check
(check (tokenize-bash "cmd > out 2> err 2>&1 < input.txt >> app")
  =>
  '((WORD "cmd")
    (GT ">")
    (WORD "out")
    (ERR_GT "2>")
    (WORD "err")
    (ERR_STDOUT "2>&1")
    (LT "<")
    (WORD "input.txt")
    (GTGT ">>")
    (WORD "app"))
) ;check

;; 命令替换与后台
(check (tokenize-bash "echo $(date) &")
  =>
  '((WORD "echo") (WORD "$(date)") (AMP "&"))
) ;check

;; 换行产出 NEWLINE token（命令分隔符），不再归入空白
(check (tokenize-bash "echo a\necho b")
  =>
  '((WORD "echo") (WORD "a") (NEWLINE "\n") (WORD "echo") (WORD "b"))
) ;check

;; while 关键字识别
(check (tokenize-bash "while true; do echo 1; done")
  =>
  '((WHILE "while")
    (WORD "true")
    (SEMI ";")
    (DO "do")
    (WORD "echo")
    (WORD "1")
    (SEMI ";")
    (DONE "done"))
) ;check

(check-report)
