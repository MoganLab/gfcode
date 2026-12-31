;; bash->sh-stem
;; 解析含 glob 元字符的命令：未引用的活动模式标记为 (sh-glob <pattern>)，
;; 引号/转义保护的通配符仍为普通字面字符串。
;;
;; 语法
;; ----
;; (bash->sh-stem text)
;;
;; 参数
;; ----
;; text : string?
;; bash 命令行源码字符串。
;;
;; 返回值
;; -----
;; pair?
;; 含未引用 glob 元字符的词标记为 (sh-glob <pattern>)；引号内或反斜杠
;; 转义的 * ? [...] 仍为普通字面字符串。

(import (scheme base) (liii check) (liii gfsh parser) (liii gfsh stem))
(check-set-mode! 'report-failed)

;; 活动模式：裸 * ? [...] 标记为 sh-glob
(check (bash->sh-stem "echo *.log") => '(echo (sh-glob "*.log")))
(check (bash->sh-stem "rm a*.txt") => '(rm (sh-glob "a*.txt")))
(check (bash->sh-stem "ls ?") => '(ls (sh-glob "?")))
(check (bash->sh-stem "cat [abc].scm") => '(cat (sh-glob "[abc].scm")))

;; 残缺的 [（无匹配 ]）按字面处理，不产生 glob
(check (bash->sh-stem "echo [unfinished") => '(echo "[unfinished"))

;; 空括号与空否定括号类按字面处理；初始 ] 是类成员而非结束符
(check (bash->sh-stem "echo [] [!]") => '(echo "[]" "[!]"))
(check (bash->sh-stem "echo []]") => '(echo (sh-glob "[]]")))
(check (bash->sh-stem "echo [!]]") => '(echo (sh-glob "[!]]")))

;; 引号内通配符是字面量，不标记 glob
(check (bash->sh-stem "echo '*.log'") => '(echo "*.log"))
(check (bash->sh-stem "echo \"[Yy]\"") => '(echo "[Yy]"))

;; 跨片段的裸括号仍是活动模式，类内被保护的元字符仍为字面量。
(check (bash->sh-stem "echo [a\\*]")
  =>
  '(echo (sh-concat (sh-glob "[a") "*" (sh-glob "]")))
) ;check
(check (bash->sh-stem "echo [\\]]")
  =>
  '(echo (sh-concat (sh-glob "[") "]" (sh-glob "]")))
) ;check
(check (bash->sh-stem "echo [a\"?\"]")
  =>
  '(echo (sh-concat (sh-glob "[a") "?" (sh-glob "]")))
) ;check
(for-each
  (lambda (text)
    (let ((ast (bash->sh-stem text)))
      (check (bash->sh-stem (sh-stem->bash ast)) => ast)
    ) ;let
  ) ;lambda
  '("echo [a\\*]" "echo [\\]]" "echo [a\"?\"]")
) ;for-each

;; 反斜杠转义的通配符是字面量，不标记 glob
(check (bash->sh-stem "echo \\*.log") => '(echo "*.log"))
(check (bash->sh-stem "echo a\\?b") => '(echo "a?b"))

;; 混合词：活动 glob 段 + 字面段拼接为 sh-concat，glob 段保留 sh-glob 标记
(check (bash->sh-stem "echo pre*.log") => '(echo (sh-glob "pre*.log")))
(check (bash->sh-stem "echo $DIR/*.log")
  =>
  '(echo (sh-concat (sh-ref "DIR") (sh-glob "/*.log")))
) ;check
(check (bash->sh-stem "echo pre$(printf x)*.log")
  =>
  '(echo (sh-concat "pre" (sh-cmd (printf "x")) (sh-glob "*.log")))
) ;check
(check (sh-stem->bash (bash->sh-stem "echo $DIR/*.log")) => "echo $DIR/*.log")
(check (sh-stem->bash (bash->sh-stem "echo pre$(printf x)*.log"))
  =>
  "echo pre$(printf x)*.log"
) ;check

;; 活动括号表达式可以跨动态展开片段，整词仍需标记并安全往返
(check (bash->sh-stem "echo [$x]")
  =>
  '(echo (sh-concat (sh-glob "[") (sh-ref "x") (sh-glob "]")))
) ;check
(check (bash->sh-stem "echo pre[$x]post")
  =>
  '(echo (sh-concat (sh-glob "pre[") (sh-ref "x") (sh-glob "]post")))
) ;check
(check (bash->sh-stem "echo [$(printf x)]")
  =>
  '(echo (sh-concat (sh-glob "[") (sh-cmd (printf "x")) (sh-glob "]")))
) ;check
(check (sh-stem->bash (bash->sh-stem "echo pre[$x]post")) => "echo pre[$x]post")
(for-each
  (lambda (text)
    (let ((ast (bash->sh-stem text)))
      (check (bash->sh-stem (sh-stem->bash ast)) => ast)
    ) ;let
  ) ;lambda
  '("echo [$x]" "echo pre[$x]post" "echo [$(printf x)]")
) ;for-each
(check (bash->sh-stem "echo \"[$x]\"")
  =>
  '(echo (sh-concat "[" (sh-ref "x") "]"))
) ;check

;; 引号和反斜杠来源必须保留：只激活裸元字符，字面元字符安全还原
(check (bash->sh-stem "echo \"*\"?") => '(echo (sh-concat "*" (sh-glob "?"))))
(check (sh-stem->bash (bash->sh-stem "echo \"*\"?")) => "echo \\*?")
(check (bash->sh-stem "echo '*'*") => '(echo (sh-concat "*" (sh-glob "*"))))
(check (sh-stem->bash (bash->sh-stem "echo '*'*")) => "echo \\**")
(check (bash->sh-stem "echo '[a]'?") => '(echo (sh-concat "[a]" (sh-glob "?"))))
(check (bash->sh-stem "echo [abc\\]") => '(echo "[abc]"))
(check (sh-stem->bash (bash->sh-stem "echo [abc\\]")) => "echo \"[abc]\"")
(for-each
  (lambda (text)
    (let ((ast (bash->sh-stem text)))
      (check (bash->sh-stem (sh-stem->bash ast)) => ast)
    ) ;let
  ) ;lambda
  '("echo \"*\"?" "echo '*'*" "echo '[a]'?" "echo [abc\\]" "echo a\\?b*")
) ;for-each

;; 重定向目标含 glob 同样标记
(check (bash->sh-stem "cat > *.out") => '(sh-out (sh-glob "*.out") (cat)))

;; 路径形态与 glob 并存时，glob 标记优先（不降级为 sh-path）
(check (bash->sh-stem "cat /*.scm") => '(cat (sh-glob "/*.scm")))

;; 往返：活动 glob 还原为裸模式（不加引号，保持 glob 语义）
(check (sh-stem->bash '(echo (sh-glob "*.log"))) => "echo *.log")
(check (sh-stem->bash '(rm (sh-glob "a*.txt"))) => "rm a*.txt")
(check (sh-stem->bash '(cat (sh-glob "[abc].scm"))) => "cat [abc].scm")

;; 往返：字面通配符按安全引号还原，不恢复为活动 glob
(check (sh-stem->bash '(echo "*.log")) => "echo \"*.log\"")
(check (sh-stem->bash '(echo "[Yy]")) => "echo \"[Yy]\"")

;; 整体往返：bash -> stem -> bash，活动 glob 保持活动
(check (sh-stem->bash (bash->sh-stem "echo *.log")) => "echo *.log")
(check (sh-stem->bash (bash->sh-stem "rm a*.txt")) => "rm a*.txt")
(check (sh-stem->bash (bash->sh-stem "cat [abc].scm")) => "cat [abc].scm")

;; 活动 glob 中的引号字面片段不得变成命令替换或命令分隔符
(check (sh-stem->bash (bash->sh-stem "echo *'$(id)'")) => "echo *\\$\\(id\\)")
(check (sh-stem->bash (bash->sh-stem "echo *'; touch owned'"))
  =>
  "echo *\\;\\ touch\\ owned"
) ;check
(for-each
  (lambda (text)
    (let ((ast (bash->sh-stem text)))
      (check (bash->sh-stem (sh-stem->bash ast)) => ast)
    ) ;let
  ) ;lambda
  '("echo *'$(id)'" "echo *'; touch owned'")
) ;for-each

;; 整体往返：字面通配符保持字面（引号保护）
(check (sh-stem->bash (bash->sh-stem "echo '*.log'")) => "echo \"*.log\"")

;; case 模式中的 glob 元字符是模式匹配语义，不标记为 sh-glob
(check (bash->sh-stem "case $f in *.scm) echo x ;; esac")
  =>
  '(sh-case (sh-ref "f") ((sh-list "*.scm") (echo "x")))
) ;check

;; 命令名本身含裸 glob 元字符：命令头是 (sh-glob ...) 节点而非符号，
;; 逆向生成必须按参数节点还原，不得对 pair 调用 symbol->string
(check (bash->sh-stem "*.sh --help") => '((sh-glob "*.sh") "--help"))
(check (sh-stem->bash '((sh-glob "*.sh") "--help")) => "*.sh --help")
(check (sh-stem->bash (bash->sh-stem "*.sh --help")) => "*.sh --help")
(check (sh-stem->bash (bash->sh-stem "*.sh | cat")) => "*.sh | cat")
(for-each
  (lambda (text)
    (let ((ast (bash->sh-stem text)))
      (check (bash->sh-stem (sh-stem->bash ast)) => ast)
    ) ;let
  ) ;lambda
  '("*.sh --help" "*.sh | cat" "*.sh" "./run*.sh x" "a?b.sh | wc -l")
) ;for-each

(check-report)
