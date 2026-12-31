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
;; token 列表。相邻片段组成 (WORD_PARTS (part ...))，各片段保留引号类型；
;; 单片段保持原 token 类型。引号未闭合时抛异常。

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

(check (tokenize-bash "git log --pretty=format:'%h %s' HEAD")
  =>
  '((WORD "git")
    (WORD "log")
    (WORD_PARTS ((WORD "--pretty=format:") (SQUOTE "%h %s")))
    (WORD "HEAD"))
) ;check
(check (tokenize-bash "--a=\"x\"'y'z --a= \"x\"")
  =>
  '((WORD_PARTS ((WORD "--a=") (STRING "x") (SQUOTE "y") (WORD "z")))
    (WORD "--a=")
    (STRING "x"))
) ;check
(check (tokenize-bash "'a'bc\"\" ''\t\"\"")
  =>
  '((WORD_PARTS ((SQUOTE "a") (WORD "bc") (STRING ""))) (SQUOTE "") (STRING ""))
) ;check
(check (tokenize-bash "if'x'|!\"y\";\"a\"2>out\n'hi'#tag # comment")
  =>
  '((WORD_PARTS ((WORD "if") (SQUOTE "x")))
    (PIPE "|")
    (WORD_PARTS ((WORD "!") (STRING "y")))
    (SEMI ";")
    (WORD_PARTS ((STRING "a") (WORD "2")))
    (GT ">")
    (WORD "out")
    (NEWLINE "\n")
    (WORD_PARTS ((SQUOTE "hi") (WORD "#tag"))))
) ;check
(check (tokenize-bash "a\\ b'$X'\"$Y\"`date`$(echo z)")
  =>
  '((WORD_PARTS ((WORD "a b")
                 (SQUOTE "$X")
                 (STRING "$Y")
                 (BACKTICK "date")
                 (WORD "$(echo z)"))))
) ;check

;; 双引号内反斜杠：bash 仅在 $ ` " \ 换行 前吃掉反斜杠，
;; 其余情况（如 grep 交替模式 \|）反斜杠保留为字面字符
(check (tokenize-bash "grep -n \"a\\|b\" f")
  =>
  '((WORD "grep") (WORD "-n") (STRING "a\\|b") (WORD "f"))
) ;check
(check (tokenize-bash "echo \"a\\nb\"") => '((WORD "echo") (STRING "a\\nb")))
;; \$ 以哨兵 U+0001 保留转义信息（issue #242）：展开层据此跳过变量展开
(check (tokenize-bash "echo \"a\\$b\"") => '((WORD "echo") (STRING "a\x01;b")))
(check (tokenize-bash "echo \"a\\\\b\"") => '((WORD "echo") (STRING "a\\b")))
(check (tokenize-bash "echo \"a\\\"b\"") => '((WORD "echo") (STRING "a\"b")))

;; 无引号反斜杠转义：吃掉 \ 保留下一字符为字面量。
;; find -exec 的 \; 终结符成普通 WORD ";"，不再是命令分隔符，
;; 后续参数（如 -print）不会被拆成新命令
(check (tokenize-bash "find . -name x -exec rm {} \\;")
  =>
  '((WORD "find")
    (WORD ".")
    (WORD "-name")
    (WORD "x")
    (WORD "-exec")
    (WORD "rm")
    (WORD "{}")
    (WORD ";"))
) ;check
(check (tokenize-bash "find . -exec echo {} \\; -print")
  =>
  '((WORD "find")
    (WORD ".")
    (WORD "-exec")
    (WORD "echo")
    (WORD "{}")
    (WORD ";")
    (WORD "-print"))
) ;check
;; \{\} 剥离反斜杠后是普通词 "{}"（find 占位符）
(check (tokenize-bash "echo \\{\\}") => '((WORD "echo") (WORD "{}")))
;; 转义元字符并入词中：a\;b → 词 "a;b"，\$ 抑制变量展开，
;; \ 空格是转义空白（词 "x y"）
(check (tokenize-bash "echo a\\;b") => '((WORD "echo") (WORD "a;b")))
(check (tokenize-bash "echo \\$HOME") => '((WORD "echo") (WORD "\x01;HOME")))
;; \~ 同样用哨兵 U+0002 保护，不触发波浪号展开
(check (tokenize-bash "echo \\~") => '((WORD "echo") (WORD "\x02;")))
;; \$(cmd) / \${x} 的展开文本整体留在词内（哨兵 + 原文），
;; 不在 ( / { 处断词产生残缺 token
(check (tokenize-bash "echo \\$(echo hi)")
  =>
  '((WORD "echo") (WORD "\x01;(echo hi)"))
) ;check
(check (tokenize-bash "echo \\${TMP}") => '((WORD "echo") (WORD "\x01;{TMP}")))
(check (tokenize-bash "echo \"\\${TMP}\"")
  =>
  '((WORD "echo") (STRING "\x01;{TMP}"))
) ;check
(check (tokenize-bash "echo x\\ y") => '((WORD "echo") (WORD "x y")))
(check (tokenize-bash "echo a\\|b") => '((WORD "echo") (WORD "a|b")))
;; 反斜杠+换行是续行符：拼接下一行（不引入分词）
(check (tokenize-bash "echo a\\\nb") => '((WORD "echo") (WORD "ab")))
(check (tokenize-bash "a\\\n'b' a\\\n 'b' \"a\\\nb\"")
  =>
  '((WORD_PARTS ((WORD "a") (SQUOTE "b")))
    (WORD "a")
    (SQUOTE "b")
    (STRING "ab"))
) ;check
(check
  (guard (e (#t (error-object-message e)))
    (tokenize-bash "echo foo'bar")
  ) ;guard
  =>
  "unterminated single quote"
) ;check
(check
  (guard (e (#t (error-object-message e)))
    (tokenize-bash "echo 'ok'\"foo")
  ) ;guard
  =>
  "unterminated double quote"
) ;check
;; 词尾悬空反斜杠：吃掉后正常结束，不产出空词
(check (tokenize-bash "echo a\\") => '((WORD "echo") (WORD "a")))
;; 含转义的词不做保留字分类：\if 是普通命令名而非 IF 关键字
(check (tokenize-bash "\\if x") => '((WORD "if") (WORD "x")))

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

;; 花括号命令分组：词首的 { 后跟空白/分隔符时才成组（bash 中
;; { 是保留字而非元字符）
(check (tokenize-bash "{ echo one; echo two; }")
  =>
  '((LBRACE "{")
    (WORD "echo")
    (WORD "one")
    (SEMI ";")
    (WORD "echo")
    (WORD "two")
    (SEMI ";")
    (RBRACE "}"))
) ;check
;; { 后紧跟普通字符不构成组：{echo 是普通词（bash 同样如此），
;; 随后的 } 仍是元字符
(check (tokenize-bash "{echo one;}")
  =>
  '((WORD "{echo") (WORD "one") (SEMI ";") (RBRACE "}"))
) ;check
;; { 后跟 ; & | 等分隔符时仍构成命令分组
(check (tokenize-bash "{ echo a;}&")
  =>
  '((LBRACE "{") (WORD "echo") (WORD "a") (SEMI ";") (RBRACE "}") (AMP "&"))
) ;check
;; find -exec 的 {} 占位符是普通词（词首 {} 不构成分组）
(check (tokenize-bash "find . -name x -exec rm {} ;")
  =>
  '((WORD "find")
    (WORD ".")
    (WORD "-name")
    (WORD "x")
    (WORD "-exec")
    (WORD "rm")
    (WORD "{}")
    (SEMI ";"))
) ;check
;; {a,b} 花括号展开式同样是普通词
(check (tokenize-bash "echo {a,b}") => '((WORD "echo") (WORD "{a,b}")))

;; 词中的 { / } 是普通字面字符，与 bash 一致：非 $ 引导的花括号不做
;; 配对、不构成命令分组（git 的 @{u}、HEAD@{1} 等引用表达式原样保留）。
(check (tokenize-bash "git rev-parse --abbrev-ref @{u}")
  =>
  '((WORD "git") (WORD "rev-parse") (WORD "--abbrev-ref") (WORD "@{u}"))
) ;check
(check (tokenize-bash "git log HEAD@{1}")
  =>
  '((WORD "git") (WORD "log") (WORD "HEAD@{1}"))
) ;check
;; 多个 } 均原样保留（bash 不对非 $ 花括号做配对）
(check (tokenize-bash "echo @{u}foo}bar")
  =>
  '((WORD "echo") (WORD "@{u}foo}bar"))
) ;check
(check (tokenize-bash "echo a}b}c") => '((WORD "echo") (WORD "a}b}c")))
;; 未闭合的 { 也按字面字符处理（与 bash 一致）
(check (tokenize-bash "echo @{u") => '((WORD "echo") (WORD "@{u")))

;; 进程替换 <(...)：产出 PROCSUB_IN token，值为内部命令文本（不含外层 <( )）
(check (tokenize-bash "diff <(echo a) <(echo b)")
  =>
  '((WORD "diff") (PROCSUB_IN "echo a") (PROCSUB_IN "echo b"))
) ;check
;; 内部可含管道与分号，原样保留交 parser 递归解析
(check (tokenize-bash "diff <(echo a | tr a A) <(echo b)")
  =>
  '((WORD "diff") (PROCSUB_IN "echo a | tr a A") (PROCSUB_IN "echo b"))
) ;check
;; 嵌套进程替换：括号配对到外层 ')'
(check (tokenize-bash "diff <(echo a) <(diff <(echo x) <(echo y))")
  =>
  '((WORD "diff") (PROCSUB_IN "echo a") (PROCSUB_IN "diff <(echo x) <(echo y)"))
) ;check
;; << 与 <<< 优先于 <(...)：<<(...) 走 heredoc 而非进程替换
(check (tokenize-bash "cat <<(EOF)") => '((WORD "cat") (HEREDOC "")))

;; `!` 仅在词首且独立（后跟空白/元字符）时是命令否定（BANG）；
;; `!=`、`!foo` 等词首 `!` 紧跟普通字符时是普通字面量，并入 WORD。
(check (tokenize-bash "! grep x f")
  =>
  '((BANG "!") (WORD "grep") (WORD "x") (WORD "f"))
) ;check
(check (tokenize-bash "!true") => '((WORD "!true")))
(check (tokenize-bash "[ ! -z x ]")
  =>
  '((WORD "[" #t) (BANG "!") (WORD "-z") (WORD "x") (WORD "]"))
) ;check
(check (tokenize-bash "[ a != b ]")
  =>
  '((WORD "[" #t) (WORD "a") (WORD "!=") (WORD "b") (WORD "]"))
) ;check
(check (tokenize-bash "a!=b") => '((WORD "a!=b")))

;; case/esac 保留字与 ;; 分支终止符
(check (tokenize-bash "case $x in a) echo A ;; esac")
  =>
  '((CASE "case")
    (WORD "$x")
    (IN "in")
    (WORD "a")
    (RPAREN ")")
    (WORD "echo")
    (WORD "A")
    (DSEMI ";;")
    (ESAC "esac"))
) ;check
;; glob 元字符留在词内，模式整体成单个 WORD；裸 glob 标 #t
(check (tokenize-bash "case $f in *.scm|a?) echo x ;; esac")
  =>
  '((CASE "case")
    (WORD "$f")
    (IN "in")
    (WORD "*.scm" #t)
    (PIPE "|")
    (WORD "a?" #t)
    (RPAREN ")")
    (WORD "echo")
    (WORD "x")
    (DSEMI ";;")
    (ESAC "esac"))
) ;check
;; ;& 与 ;;& 是 bash 4+ fall-through 终止符，独立成 token
(check (tokenize-bash "a ;& b") => '((WORD "a") (SEMIAMP ";&") (WORD "b")))
(check (tokenize-bash "a ;;& b") => '((WORD "a") (DSEMIAMP ";;&") (WORD "b")))
;; 单个 ; 仍是 SEMI，不受影响
(check (tokenize-bash "a ; b") => '((WORD "a") (SEMI ";") (WORD "b")))

(check-report)
