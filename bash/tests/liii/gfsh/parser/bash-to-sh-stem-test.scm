;; bash->sh-stem
;; 将 bash 命令行文本解析为 sh-stem 语法树。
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
;; 解析生成的 sh-stem 结构节点。

(import (scheme base)
  (scheme file)
  (scheme read)
  (liii check)
  (liii os)
  (liii gfsh parser)
) ;import

(check-set-mode! 'report-failed)

;; 4.1 单条命令
(check (bash->sh-stem "echo hello world") => '(echo "hello" "world"))
(check (bash->sh-stem "git status") => '(git "status"))
(check (bash->sh-stem "git commit -m \"commit message\"")
  =>
  '(git "commit" "-m" "commit message")
) ;check
(check (bash->sh-stem "ls -l") => '(ls "-l"))

;; 多行脚本：换行是命令分隔符，后续命令不得被当作前条参数
(check (bash->sh-stem "echo a\necho b") => '(sh-seq (echo "a") (echo "b")))
(check (bash->sh-stem "cd /tmp\nls\n") => '(sh-seq (cd (sh-path "/tmp")) (ls)))
(check (bash->sh-stem "if true; then\n  echo a\nfi\n")
  =>
  '(sh-if (true) (echo "a") (noop))
) ;check
(check (bash->sh-stem "for x in a b\ndo echo $x\ndone")
  =>
  '(sh-for "x" (sh-list "a" "b") (echo (sh-ref "x")))
) ;check
(check (bash->sh-stem "(\n cd /tmp\n pwd\n)")
  =>
  '(gfsh (cd (sh-path "/tmp")) (pwd))
) ;check
(check (bash->sh-stem "\n\necho a\n\n") => '(echo "a"))
;; 4.2 命令组合
(check (bash->sh-stem "git add . && git commit -m \"x\"")
  =>
  '(sh-and (git "add" ".") (git "commit" "-m" "x"))
) ;check
(check (bash->sh-stem "false || echo ok") => '(sh-or (false) (echo "ok")))
(check (bash->sh-stem "cd /tmp ; ls") => '(sh-seq (cd (sh-path "/tmp")) (ls)))
(check (bash->sh-stem "ls | grep foo") => '(sh-pipe (ls) (grep "foo")))
(check (bash->sh-stem "if true; then echo a; else echo b; fi")
  =>
  '(sh-if (true) (echo "a") (echo "b"))
) ;check
(check (bash->sh-stem "if true; then echo a; fi")
  =>
  '(sh-if (true) (echo "a") (noop))
) ;check
;; elif 链与 test 裸 "=" 运算符的解析测试见 bash-if-elif-test.scm（本文件行数受限）
(check (bash->sh-stem "! grep x f") => '(sh-not (grep "x" "f")))
(check (bash->sh-stem "! true") => '(sh-not (true)))
;; 4.2.1 `[ ]`/test 内的 `!` 与 `!=`：`!` 在参数位是 test 的否定
;; 运算符而非命令否定，`!=` 是字符串不等运算符，均按字面量参数解析。
(check (bash->sh-stem "[ ! -z x ]") => '([ "!" "-z" "x" "]"))
(check (bash->sh-stem "test ! -z x") => '(test "!" "-z" "x"))
(check (bash->sh-stem "[ a != b ]") => '([ "a" "!=" "b" "]"))
(check (bash->sh-stem "!true") => '(!true))
;; 4.3 重定向
(check (bash->sh-stem "git status > out.txt")
  =>
  '(sh-out "out.txt" (git "status"))
) ;check
(check (bash->sh-stem "git status >> out.txt")
  =>
  '(sh-append "out.txt" (git "status"))
) ;check
(check (bash->sh-stem "make 2> err.txt") => '(sh-err "err.txt" (make)))
(check (bash->sh-stem "make 2>&1") => '(sh-err 'stdout (make)))
(check (bash->sh-stem "wc -l < in.txt") => '(sh-in "in.txt" (wc "-l")))
(check (bash->sh-stem "cmd > /dev/null")
  =>
  '(sh-out (sh-path "/dev/null") (cmd))
) ;check
(check (bash->sh-stem "cmd > f 2> g") => '(sh-err "g" (sh-out "f" (cmd))))

;; 重定向目标里的变量/命令替换与普通参数一样展开为节点，
;; 执行时再展开为实际路径，而非把 $OUT 当字面文件名落盘。
(check (bash->sh-stem "echo hi > $OUT") => '(sh-out (sh-ref "OUT") (echo "hi")))
(check (bash->sh-stem "echo hi > \"$OUT/file\"")
  =>
  '(sh-out (sh-concat (sh-ref "OUT") "/file") (echo "hi"))
) ;check
(check (bash->sh-stem "echo hi > $OUT/$SUB.txt")
  =>
  '(sh-out (sh-concat (sh-ref "OUT") "/" (sh-ref "SUB") ".txt") (echo "hi"))
) ;check
(check (bash->sh-stem "make 2> $ERR") => '(sh-err (sh-ref "ERR") (make)))
(check (bash->sh-stem "wc -l < $IN") => '(sh-in (sh-ref "IN") (wc "-l")))
;; 单引号内变量不展开：保留为字面字符串
(check (bash->sh-stem "echo hi > '$OUT'") => '(sh-out "$OUT" (echo "hi")))
(check (bash->sh-stem "echo hi > $(mktemp)")
  =>
  '(sh-out (sh-cmd (mktemp)) (echo "hi"))
) ;check
(check (bash->sh-stem "cmd > f 2> $G")
  =>
  '(sh-err (sh-ref "G") (sh-out "f" (cmd)))
) ;check
(check (bash->sh-stem "cat <<EOF\nline1\nline2\nEOF")
  =>
  '(sh-in (sh-heredoc "line1\nline2\n") (cat))
) ;check
;; here-string <<<：内容来自随后的引号串/词（附尾换行），不得静默丢成空串
(check (bash->sh-stem "cat <<< \"s\"") => '(sh-in (sh-heredoc "s\n") (cat)))
(check (bash->sh-stem "cat <<< hello") => '(sh-in (sh-heredoc "hello\n") (cat)))
(check (bash->sh-stem "cat <<< \\*.log")
  =>
  '(sh-in (sh-heredoc "*.log\n") (cat))
) ;check
(check (bash->sh-stem "cat <<< \"?.log\"")
  =>
  '(sh-in (sh-heredoc "?.log\n") (cat))
) ;check
(check (bash->sh-stem "cat <<< '[abc]'")
  =>
  '(sh-in (sh-heredoc "[abc]\n") (cat))
) ;check
(check-catch 'value-error (bash->sh-stem "cat <<<"))

;; 重定向缺目标/目标非法：可读 value-error 而非 cadr/cddr 原生崩溃
(check-catch 'value-error (bash->sh-stem "echo hi >"))
(check-catch 'value-error (bash->sh-stem "echo hi 2>"))
(check-catch 'value-error (bash->sh-stem "echo hi > ; ls"))
;; 裸 for：可读 value-error 而非 car 空列表崩溃
(check-catch 'value-error (bash->sh-stem "for"))
;; 4.4 后台
(check (bash->sh-stem "make &") => '(sh-bg (make)))
(check (bash->sh-stem "A && B &") => '(sh-bg (sh-and (A) (B))))
;; & 与 ; 同为命令分隔符：左侧后台、右侧继续解析，不再报 trailing tokens
(check (bash->sh-stem "sleep 1 & echo next")
  =>
  '(sh-seq (sh-bg (sleep "1")) (echo "next"))
) ;check
(check (bash->sh-stem "true & true") => '(sh-seq (sh-bg (true)) (true)))
(check (bash->sh-stem "a; b & c") => '(sh-seq (a) (sh-bg (b)) (c)))
(check (bash->sh-stem "a & b &") => '(sh-seq (sh-bg (a)) (sh-bg (b))))
;; 4.5 环境变量
(check (bash->sh-stem "env FOO=bar git status")
  =>
  '(env "FOO=bar" "git" "status")
) ;check
(check (bash->sh-stem "FOO=bar git status") => '(env "FOO=bar" "git" "status"))
(check (bash->sh-stem "FOO=bar BAZ=qux make test")
  =>
  '(env "FOO=bar" "BAZ=qux" "make" "test")
) ;check
;; 赋值值带引号：WORD("KEY=") 与紧邻 STRING/SQUOTE 必须合并，不得崩溃/拆错
(check (bash->sh-stem "FOO=\"a b\" printenv FOO")
  =>
  '(env "FOO=a b" "printenv" "FOO")
) ;check
(check (bash->sh-stem "export MSG=\"hello world\"")
  =>
  '(sh-set "MSG" "hello world")
) ;check
;; 4.6 变量赋值与展开
(check (bash->sh-stem "export FOO=bar") => '(sh-set "FOO" "bar"))
(check (bash->sh-stem "FOO=bar") => '(sh-set "FOO" "bar"))
(check (bash->sh-stem "export FOO=bar BAZ=qux")
  =>
  '(sh-seq (sh-set "FOO" "bar") (sh-set "BAZ" "qux"))
) ;check
(check (bash->sh-stem "export FOO=bar; echo $FOO")
  =>
  '(sh-seq (sh-set "FOO" "bar") (echo (sh-ref "FOO")))
) ;check
;; export 后跟非赋值 token：可读 value-error 而非 substring 原生崩溃
(check-catch 'value-error (bash->sh-stem "export FOO"))
(check (bash->sh-stem "echo $HOME") => '(echo (sh-ref "HOME")))
;; $? 是 bash 特殊参数（上一条命令退出码），单字符名，
;; 不与普通变量混同：$? 整体识别为 (sh-ref "?")。
(check (bash->sh-stem "echo $?") => '(echo (sh-ref "?")))
(check (bash->sh-stem "echo code=$?")
  =>
  '(echo (sh-concat "code=" (sh-ref "?")))
) ;check
(check (bash->sh-stem "echo $?$?")
  =>
  '(echo (sh-concat (sh-ref "?") (sh-ref "?")))
) ;check
(check (bash->sh-stem "echo a$?b") => '(echo (sh-concat "a" (sh-ref "?") "b")))
;; $? 后紧跟普通字符应正确分词：$? 单独识别，后续字符为字面量
;; （bash 实测：FOO=xyz; echo $?FOO 输出 0FOO，FOO 不是变量引用）
(check (bash->sh-stem "echo $?FOO") => '(echo (sh-concat (sh-ref "?") "FOO")))
;; 默认值展开不属于 gfsh 的 bash 子集：解析阶段明确拒绝，不静默改写
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (bash->sh-stem "echo ${HOME:-fallback}")
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg
    =>
    "gfsh: unsupported syntax: ${HOME:-fallback} (default-value syntax is not supported)"
  ) ;check
) ;let
(check-catch 'value-error (bash->sh-stem "echo ${HOME-fallback}"))
(check-catch 'value-error (bash->sh-stem "echo \"${HOME:=fallback}\""))
(check (bash->sh-stem "ls $DIR/$SUB")
  =>
  '(ls (sh-concat (sh-ref "DIR") "/" (sh-ref "SUB")))
) ;check
(check (bash->sh-stem "echo $A-$B")
  =>
  '(echo (sh-concat (sh-ref "A") "-" (sh-ref "B")))
) ;check
(check (bash->sh-stem "echo prefix-$VAR-suffix")
  =>
  '(echo (sh-concat "prefix-" (sh-ref "VAR") "-suffix"))
) ;check
(check (bash->sh-stem "echo $(date)") => '(echo (sh-cmd (date))))
(check (bash->sh-stem "echo `seq 1 10`") => '(echo (sh-cmd (seq "1" "10"))))
;; 4.6.1 命令名位的命令替换：词首 $() 与 `...` 同样展开为 sh-cmd 节点，
;; 不再被当作带 $ 的字面 symbol。内部可含 || 等复合结构。
(check (bash->sh-stem "$(echo hi)") => '((sh-cmd (echo "hi"))))
(check (bash->sh-stem "`echo hi`") => '((sh-cmd (echo "hi"))))
(check (bash->sh-stem "$(a || b)") => '((sh-cmd (sh-or (a) (b)))))
(check (bash->sh-stem "$(echo hi) extra") => '((sh-cmd (echo "hi")) "extra"))
;; 4.7 子shell
(check (bash->sh-stem "( cd /tmp; pwd )")
  =>
  '(gfsh (cd (sh-path "/tmp")) (pwd))
) ;check
(check (bash->sh-stem "( make; make test )") => '(gfsh (make) (make "test")))
;; 4.7.1 输入进程替换 <(...)：解析为 sh-proc-in 节点，内部命令递归解析
(check (bash->sh-stem "cat <(echo hello)")
  =>
  '(cat (sh-proc-in (echo "hello")))
) ;check
;; 多个进程替换并列，经典 diff 用例
(check (bash->sh-stem "diff <(echo a) <(echo b)")
  =>
  '(diff (sh-proc-in (echo "a")) (sh-proc-in (echo "b")))
) ;check
;; 内部可含管道、分号等复合命令
(check (bash->sh-stem "diff <(echo a | tr a A) <(echo b)")
  =>
  '(diff (sh-proc-in (sh-pipe (echo "a") (tr "a" "A"))) (sh-proc-in (echo "b")))
) ;check
;; 嵌套进程替换
(check (bash->sh-stem "diff <(echo a) <(diff <(echo x) <(echo y))")
  =>
  '(diff (sh-proc-in (echo "a"))
     (sh-proc-in (diff (sh-proc-in (echo "x")) (sh-proc-in (echo "y")))))
) ;check
;; 4.8 当前 shell 命令分组：保留 sh-group 边界，不隔离 cwd 或变量
(check (bash->sh-stem "{ cd /tmp; pwd; }")
  =>
  '(sh-group (cd (sh-path "/tmp")) (pwd))
) ;check
;; { 后紧跟普通字符不构成组（bash 中 { 是保留字，需后跟空白；
;; 词首 {} / {a,b} 等字面词的用例见 bash-brace-word-test.scm）
(check-catch 'value-error (bash->sh-stem "{echo one;echo two;}"))
(check (bash->sh-stem "{ echo one; } && { echo two; }")
  =>
  '(sh-and (sh-group (echo "one")) (sh-group (echo "two")))
) ;check
(check (bash->sh-stem "! { false; } || echo fallback")
  =>
  '(sh-or (sh-not (sh-group (false))) (echo "fallback"))
) ;check
(check (bash->sh-stem "{ echo a; echo b; } > out.txt")
  =>
  '(sh-out "out.txt" (sh-group (echo "a") (echo "b")))
) ;check
(check (bash->sh-stem "{\n cd /tmp\n pwd\n}")
  =>
  '(sh-group (cd (sh-path "/tmp")) (pwd))
) ;check
(check (bash->sh-stem "{ { echo inner; }; }")
  =>
  '(sh-group (sh-group (echo "inner")))
) ;check
(check (bash->sh-stem "{ echo a; echo b; } >> out.txt")
  =>
  '(sh-append "out.txt" (sh-group (echo "a") (echo "b")))
) ;check
(check (bash->sh-stem "{ cat; } < in.txt")
  =>
  '(sh-in "in.txt" (sh-group (cat)))
) ;check
(check-catch 'value-error (bash->sh-stem "{ echo one;"))
(check-catch 'value-error (bash->sh-stem "{ echo one }"))
(check-catch 'value-error (bash->sh-stem "{ true; } trailing"))
;; 4.9 for 循环
(check (bash->sh-stem "for x in a b c; do echo $x; done")
  =>
  '(sh-for "x" (sh-list "a" "b" "c") (echo (sh-ref "x")))
) ;check
(check (bash->sh-stem "for f in a b; do echo $f; touch $f.txt; done")
  =>
  '(sh-for "f"
     (sh-list "a" "b")
     (sh-seq (echo (sh-ref "f")) (touch (sh-concat (sh-ref "f") ".txt"))))
) ;check
(check (bash->sh-stem "for x in $(seq 1 10); do echo $x; done")
  =>
  '(sh-for "x" (sh-list (sh-cmd (seq "1" "10"))) (echo (sh-ref "x")))
) ;check
(check (bash->sh-stem "for x in `date`; do echo x$x; done")
  =>
  '(sh-for "x" (sh-list (sh-cmd (date))) (echo (sh-concat "x" (sh-ref "x"))))
) ;check
(check (bash->sh-stem "for x in a b $(seq 1 3); do echo $x; done")
  =>
  '(sh-for "x" (sh-list "a" "b" (sh-cmd (seq "1" "3"))) (echo (sh-ref "x")))
) ;check
;; 4.10 while 循环语法识别
;; while 解析为 (sh-while cond body)，执行层不支持会在 sh-stem-eval
;; 时报错；但解析阶段必须成功，否则 guard 会对含 while 的命令整条拦截。
(check (bash->sh-stem "while true; do echo 1; done")
  =>
  '(sh-while (true) (echo "1"))
) ;check
(check (bash->sh-stem "while [ $i -lt 10 ]; do echo $i; done")
  =>
  '(sh-while ([ (sh-ref "i") "-lt" "10" "]") (echo (sh-ref "i")))
) ;check
(check (bash->sh-stem "while read line; do echo $line; done")
  =>
  '(sh-while (read "line") (echo (sh-ref "line")))
) ;check
;; while 与 && 组合：while 作为右侧操作数，解析为 sh-while 节点
(check (bash->sh-stem "echo start && while true; do echo 1; done")
  =>
  '(sh-and (echo "start") (sh-while (true) (echo "1")))
) ;check

;; 缺少 'do' / 'done' 仍是语法错误（解析阶段报错）。
;; 注意 (error "msg") 形式的 error-id 是消息本身，用 guard 取消息验证。
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (bash->sh-stem "while true")
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg => "expected 'do' after while condition")
) ;let
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (bash->sh-stem "while true; do echo 1")
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg => "expected 'done' in while loop")
) ;let

;; while 作为命令参数时按普通词解析
(check (bash->sh-stem "echo while") => '(echo "while"))
(check (bash->sh-stem "grep while file.txt") => '(grep "while" "file.txt"))

;; type 命令与关键字作为参数解析
(check (bash->sh-stem "type cd") => '(type "cd"))
(check (bash->sh-stem "type -t echo") => '(type "-t" "echo"))
(check (bash->sh-stem "type -a python") => '(type "-a" "python"))
(check (bash->sh-stem "type if") => '(type "if"))
(check (bash->sh-stem "type for") => '(type "for"))
(check (bash->sh-stem "type while") => '(type "while"))
(check (bash->sh-stem "type export") => '(type "export"))
(check (bash->sh-stem "type in") => '(type "in"))
(check (bash->sh-stem "type do") => '(type "do"))
(check (bash->sh-stem "type done") => '(type "done"))
;; 4.11 波浪号展开：词首 ~ 标记为 sh-tilde，~/rest 包成 sh-concat
(check (bash->sh-stem "cd ~") => '(cd (sh-tilde)))
(check (bash->sh-stem "cd ~/git") => '(cd (sh-concat (sh-tilde) "/git")))
(check (bash->sh-stem "ls ~/a/b") => '(ls (sh-concat (sh-tilde) "/a/b")))
(check (bash->sh-stem "echo ~") => '(echo (sh-tilde)))
;; 引号内 ~ 不展开（lexer 产 STRING/SQUOTE，不走 parse-word-elements）
(check (bash->sh-stem "echo \"~\"") => '(echo "~"))
(check (bash->sh-stem "echo '~'") => '(echo "~"))
;; ~ 不在词首：保留字面量
(check (bash->sh-stem "echo a~b") => '(echo "a~b"))
;; ~user 不支持：保留字面量（graceful 降级，与 bash 中该用户不存在时一致）
(check (bash->sh-stem "cd ~user") => '(cd "~user"))
(check (bash->sh-stem "cd ~user/git") => '(cd "~user/git"))
;; 4.12 函数定义不支持：name() { ... } 与 function name { ... }
;; 两种形式均明确报可读 value-error，而非模糊的 "expected word or string token"
(check-catch 'value-error (bash->sh-stem "demo() { echo hi; }"))
(check-catch 'value-error (bash->sh-stem "function demo { echo hi; }"))
(check-catch 'value-error (bash->sh-stem "demo() {\n  echo hi\n}"))
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (bash->sh-stem "demo() { echo hi; }")
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg
    =>
    "gfsh: function definition is not supported, e.g. 'name() { ... }' and 'function name { ... }'"
  ) ;check
) ;let
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (bash->sh-stem "function demo { echo hi; }")
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg
    =>
    "gfsh: function definition is not supported, e.g. 'name() { ... }' and 'function name { ... }'"
  ) ;check
) ;let
;; 4.13 词中花括号原样保留（git @{u} / HEAD@{1} 等引用表达式；
;; 词首 {} / {a,b} 见 bash-brace-word-test.scm）
;; 与 bash 一致：非 $ 引导的 { } 是普通字面字符，不做配对。
(check (bash->sh-stem "git rev-parse --abbrev-ref @{u}")
  =>
  '(git "rev-parse" "--abbrev-ref" "@{u}")
) ;check
(check (bash->sh-stem "git log HEAD@{1}") => '(git "log" "HEAD@{1}"))
(check (bash->sh-stem "echo @{u}foo}bar") => '(echo "@{u}foo}bar"))
(check (bash->sh-stem "echo a}b}c") => '(echo "a}b}c"))
(check (bash->sh-stem "echo @{u") => '(echo "@{u"))

;; 4.14 `=` 结尾 WORD 与紧邻引号串合并为一个词：lexer 因 " 是 special-char
;; 在 = 处断词拆成 WORD+STRING，parser 需还原为单个参数（与赋值 MSG="..." 同类），
;; 否则 git 的 --pretty 值会被拆成独立参数。
(check (bash->sh-stem "git show --pretty=\"%H%n%s%n%n%b\" b108326")
  =>
  '(git "show" "--pretty=%H%n%s%n%n%b" "b108326")
) ;check
(check (bash->sh-stem "git log --format=\"%h %s\" HEAD")
  =>
  '(git "log" "--format=%h %s" "HEAD")
) ;check
;; 引号串内有变量：合并后仍经 parse-word-elements 展开
(check (bash->sh-stem "git show --pretty=\"$H\" b")
  =>
  '(git "show" (sh-concat "--pretty=" (sh-ref "H")) "b")
) ;check

(check-report)
