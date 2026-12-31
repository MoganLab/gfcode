;; sh-stem->bash
;; 把 sh-stem 结构逆向生成为 bash 命令文本。
;;
;; 语法
;; ----
;; (sh-stem->bash stem)
;;
;; 参数
;; ----
;; stem : pair?
;; sh-stem 结构节点。
;;
;; 返回值
;; -----
;; string?
;; 生成的 bash 命令文本。

(import (scheme base)
  (scheme read)
  (scheme file)
  (liii check)
  (liii gfsh stem)
  (liii gfsh parser)
) ;import

(check-set-mode! 'report-failed)

;; 4.1 单条命令
(check (sh-stem->bash '(echo "hello" "world")) => "echo hello world")
(check (sh-stem->bash '(git "status")) => "git status")
(check (sh-stem->bash '(git "commit" "-m" "commit message"))
  =>
  "git commit -m \"commit message\""
) ;check
(check (sh-stem->bash '(ls "-l")) => "ls -l")

;; 4.2 命令组合
;; 无元字符的短串不需引号（旧 -m 特例已移除，规则只看内容）
(check (sh-stem->bash '(sh-and (git "add" ".") (git "commit" "-m" "x")))
  =>
  "git add . && git commit -m x"
) ;check
(check (sh-stem->bash '(sh-or (false) (echo "ok"))) => "false || echo ok")
(check (sh-stem->bash '(sh-pipe (ls) (grep "foo"))) => "ls | grep foo")
(check (sh-stem->bash '(sh-if (true) (echo "a") (echo "b")))
  =>
  "if true; then echo a; else echo b; fi"
) ;check
(check (sh-stem->bash '(sh-if (true) (echo "a") (noop)))
  =>
  "if true; then echo a; fi"
) ;check
;; elif 解析为嵌套 sh-if，还原为嵌套 if（与 elif 语义等价）后往返一致
(check
  (sh-stem->bash '(sh-if (false) (echo "a") (sh-if (true) (echo "b") (noop))))
  =>
  "if false; then echo a; else if true; then echo b; fi; fi"
) ;check
(check (bash->sh-stem (sh-stem->bash (bash->sh-stem "if false; then echo a; elif true; then echo b; else echo c; fi")
                      ) ;sh-stem->bash
       ) ;bash->sh-stem
  =>
  '(sh-if (false) (echo "a") (sh-if (true) (echo "b") (echo "c")))
) ;check
(check (sh-stem->bash '(sh-not (grep "x" "f"))) => "! grep x f")
(check (sh-stem->bash '(sh-not (true))) => "! true")

;; 4.2.1 test 运算符位的 `!`/`!=` 还原时不加引号：引号化会令 bash
;; 的 `[`/test 把它们当普通字符串参数而非运算符，破坏否定/不等语义。
(check (sh-stem->bash '([ "!" "-z" "x" "]")) => "[ ! -z x \"]\"")
(check (sh-stem->bash '(test "!" "-z" "x")) => "test ! -z x")
(check (sh-stem->bash '([ "a" "!=" "b" "]")) => "[ a != b \"]\"")

;; 4.3 重定向
(check (sh-stem->bash '(sh-out "out.txt" (git "status")))
  =>
  "git status > out.txt"
) ;check
(check (sh-stem->bash '(sh-append "out.txt" (git "status")))
  =>
  "git status >> out.txt"
) ;check
(check (sh-stem->bash '(sh-err "err.txt" (make))) => "make 2> err.txt")
(check (sh-stem->bash '(sh-err 'stdout (make))) => "make 2>&1")
(check (sh-stem->bash '(sh-in "in.txt" (wc "-l"))) => "wc -l < in.txt")
(check (sh-stem->bash '(sh-out "/dev/null" (cmd))) => "cmd > /dev/null")
;; 重定向目标含空格：必须加引号，否则后半变成命令参数
(check (sh-stem->bash '(sh-out "my file.txt" (ls))) => "ls > \"my file.txt\"")
(check
  (sh-stem->bash '(sh-err "g" (sh-out "f" (cmd))))
  =>
  "cmd > f 2> g"
) ;check
;; 重定向目标为变量/拼接节点：还原为 $OUT / $OUT/file 形式
(check (sh-stem->bash '(sh-out (sh-ref "OUT") (echo "hi"))) => "echo hi > $OUT")
(check
  (sh-stem->bash '(sh-out (sh-concat (sh-ref "OUT") "/file") (echo "hi")))
  =>
  "echo hi > $OUT/file"
) ;check
(check (sh-stem->bash '(sh-err (sh-ref "ERR") (make))) => "make 2> $ERR")
(check (sh-stem->bash '(sh-in (sh-ref "IN") (wc "-l"))) => "wc -l < $IN")
(check
  (sh-stem->bash '(sh-out (sh-cmd (mktemp)) (echo "hi")))
  =>
  "echo hi > $(mktemp)"
) ;check
(check (sh-stem->bash '(sh-in (sh-heredoc "line1\nline2\n") (cat)))
  =>
  "cat <<EOF\nline1\nline2\nEOF"
) ;check
;; heredoc 内容无尾换行：必须补换行，否则结束标记粘连无法终止
(check (sh-stem->bash '(sh-in (sh-heredoc "no-newline") (cat)))
  =>
  "cat <<EOF\nno-newline\nEOF"
) ;check
;; 内容含 EOF 行：换用不冲突的 marker，避免提前终止
(check (sh-stem->bash '(sh-in (sh-heredoc "a\nEOF\nb\n") (cat)))
  =>
  "cat <<EOF_1\na\nEOF\nb\nEOF_1"
) ;check

;; 4.4 后台运行
(check (sh-stem->bash '(sh-bg (make))) => "make &")
;; 复合操作数包 ( ... ) &，保证整体后台化而非仅最后一条
(check
  (sh-stem->bash '(sh-bg (sh-and (A) (B))))
  =>
  "( A && B ) &"
) ;check
(check
  (sh-stem->bash '(sh-bg (sh-seq (true) (true))))
  =>
  "( true; true ) &"
) ;check
;; seq 内嵌 sh-bg：& 后不得拼 ; （&; 非法 bash），换行分隔
(check
  (sh-stem->bash '(sh-seq (sh-bg (true)) (true)))
  =>
  "true &\ntrue"
) ;check

;; 4.5 环境变量
(check (sh-stem->bash '(env "FOO=bar" "git" "status")) => "FOO=bar git status")
(check (sh-stem->bash '(env "FOO=bar" "BAZ=qux" "make" "test"))
  =>
  "FOO=bar BAZ=qux make test"
) ;check

;; 4.6 变量赋值与展开
(check (sh-stem->bash '(sh-set "FOO" "bar")) => "export FOO=bar")
;; 赋值值含空格/引号：只引值部分，不得生成 export MSG=hello world
(check (sh-stem->bash '(sh-set "MSG" "hello world"))
  =>
  "export MSG=\"hello world\""
) ;check
(check (sh-stem->bash '(env "FOO=a b" "printenv" "FOO"))
  =>
  "FOO=\"a b\" printenv FOO"
) ;check
(check (sh-stem->bash '(echo (sh-ref "HOME"))) => "echo $HOME")
(check
  (sh-stem->bash '(ls (sh-concat (sh-ref "DIR") "/" (sh-ref "SUB"))))
  =>
  "ls $DIR/$SUB"
) ;check
(check
  (sh-stem->bash '(echo (sh-concat (sh-ref "A") "-" (sh-ref "B"))))
  =>
  "echo $A-$B"
) ;check
(check
  (sh-stem->bash '(echo (sh-concat "prefix-" (sh-ref "VAR") "-suffix")))
  =>
  "echo prefix-$VAR-suffix"
) ;check
(check
  (sh-stem->bash '(echo (sh-cmd (date))))
  =>
  "echo $(date)"
) ;check

;; 进程替换 <(...) 还原为 <( ... )，内部命令按常规转回 bash
(check
  (sh-stem->bash '(cat (sh-proc-in (echo "hello"))))
  =>
  "cat <( echo hello )"
) ;check
(check
  (sh-stem->bash '(diff (sh-proc-in (echo "a")) (sh-proc-in (echo "b"))))
  =>
  "diff <( echo a ) <( echo b )"
) ;check
;; 嵌套进程替换
(check
  (sh-stem->bash
    '(diff (sh-proc-in (echo "a"))
       (sh-proc-in (diff (sh-proc-in (echo "x")) (sh-proc-in (echo "y")))))
  ) ;sh-stem->bash
  =>
  "diff <( echo a ) <( diff <( echo x ) <( echo y ) )"
) ;check

;; 安全引号：内部 " $ ` \ 必须转义，不得生成额外命令/意外展开
(check (sh-stem->bash '(echo "a\"; rm x; echo \""))
  =>
  "echo \"a\\\"; rm x; echo \\\"\""
) ;check
(check (sh-stem->bash '(echo "a`id`")) => "echo \"a\\`id\\`\"")
(check (sh-stem->bash '(echo "a$b")) => "echo \"a\\$b\"")
;; glob 字符需引号，避免生成文本触发通配
(check (sh-stem->bash '(echo "*.txt")) => "echo \"*.txt\"")

;; 4.7 子shell
(check (sh-stem->bash '(gfsh (cd "/tmp") (pwd))) => "( cd /tmp; pwd )")
(check (sh-stem->bash '(gfsh (make) (make "test"))) => "( make; make test )")

;; 4.8 当前 shell 命令分组：保留整组边界与末尾分号
(check (sh-stem->bash '(sh-group (cd "/tmp") (pwd))) => "{ cd /tmp; pwd; }")
(check
  (sh-stem->bash '(sh-out "out.txt" (sh-group (echo "a") (echo "b"))))
  =>
  "{ echo a; echo b; } > out.txt"
) ;check
(check
  (sh-stem->bash
    '(sh-or (sh-not (sh-group (false))) (echo "fallback"))
  ) ;sh-stem->bash
  =>
  "! { false; } || echo fallback"
) ;check

;; 4.9 for 循环
(check
  (sh-stem->bash '(sh-for "x" (sh-list "a" "b" "c") (echo (sh-ref "x"))))
  =>
  "for x in a b c; do echo $x; done"
) ;check
(check
  (sh-stem->bash
    '(sh-for "x" (sh-list (sh-cmd (seq "1" "10"))) (echo (sh-ref "x")))
  ) ;sh-stem->bash
  =>
  "for x in $(seq 1 10); do echo $x; done"
) ;check

;; 4.9.1 while 循环逆向生成（与 bash->sh-stem 往返一致）
(check (sh-stem->bash '(sh-while (true) (echo "1")))
  =>
  "while true; do echo 1; done"
) ;check
(check
  (sh-stem->bash '(sh-while ([ (sh-ref "i") "-lt" "10" "]") (echo (sh-ref "i"))))
  =>
  "while [ $i -lt 10 \"]\"; do echo $i; done"
) ;check

;; sh-tilde 还原为 ~（与 bash->sh-stem 往返一致）
(check (sh-stem->bash '(cd (sh-tilde))) => "cd ~")
(check
  (sh-stem->bash '(cd (sh-concat (sh-tilde) "/git")))
  =>
  "cd ~/git"
) ;check
(check
  (sh-stem->bash '(ls (sh-concat (sh-tilde) "/a/b")))
  =>
  "ls ~/a/b"
) ;check

;; 4.9.2 case 逆向生成：模式保留 glob 元字符（不加引号，否则
;; 退化为字面匹配）；空分支体还原为 :。
(check
  (sh-stem->bash '(sh-case (sh-ref "x") ((sh-list "a") (echo "A"))))
  =>
  "case $x in a) echo A ;; esac"
) ;check
(check
  (sh-stem->bash '(sh-case (sh-ref "f")
                    ((sh-list "*.scm") (echo "scheme"))
                    ((sh-list "*") (echo "other")))
  ) ;sh-stem->bash
  =>
  "case $f in *.scm) echo scheme ;; *) echo other ;; esac"
) ;check
(check
  (sh-stem->bash '(sh-case (sh-ref "x")
                    ((sh-list "a" "b") (echo "AB"))
                    ((sh-list "skip") (noop)))
  ) ;sh-stem->bash
  =>
  "case $x in a | b) echo AB ;; skip) : ;; esac"
) ;check
;; 模式含空白时仅转义空白，不抑制 glob
(check
  (sh-stem->bash '(sh-case (sh-ref "x") ((sh-list "a b") (echo "AB"))))
  =>
  "case $x in a\\ b) echo AB ;; esac"
) ;check
;; 往返一致：bash -> stem -> bash -> stem 结构不变
(check
  (bash->sh-stem
    (sh-stem->bash '(sh-case (sh-ref "x")
                      ((sh-list "[Yy]") (echo "yes"))
                      ((sh-list "*") (echo "other")))
    ) ;sh-stem->bash
  ) ;bash->sh-stem
  =>
  '(sh-case (sh-ref "x")
     ((sh-list "[Yy]") (echo "yes"))
     ((sh-list "*") (echo "other")))
) ;check

;; case 拼接模式：控制符仍为字面量，变量边界与裸通配符不变
(for-each
  (lambda (src)
    (let* ((ast (bash->sh-stem src)) (text (sh-stem->bash ast)))
      (check text => src)
      (check (bash->sh-stem text) => ast)
    ) ;let*
  ) ;lambda
  '("case $x in $p\\|xyz) echo ok ;; esac"
    "case $x in $p\\$suffix*) echo ok ;; esac"
    "case $x in ${var}suffix?) echo ok ;; esac"
    "case $x in $p\\;x\\&y) echo ok ;; esac")
) ;for-each

;; 混合模式中的裸通配符保持模式语义，不被通用参数字面量转义
(for-each
  (lambda (src)
    (let ((ast (bash->sh-stem src)))
      (check (sh-stem->bash ast) => "case $x in $v*) echo hit ;; esac")
      (check (bash->sh-stem (sh-stem->bash ast)) => ast)
    ) ;let
  ) ;lambda
  '("case $x in \"$v\"*) echo hit ;; esac" "case $x in $v*) echo hit ;; esac")
) ;for-each
(check (bash->sh-stem "case $x in \"$v\"*) echo hit ;; esac")
  =>
  '(sh-case (sh-ref "x") ((sh-list (sh-concat (sh-ref "v") "*")) (echo "hit")))
) ;check
(check (sh-stem->bash (bash->sh-stem "case $x in \"$v\"'[a]'*) echo hit ;; esac"))
  =>
  "case $x in $v[a]*) echo hit ;; esac"
) ;check

(for-each
  (lambda (src) (check (sh-stem->bash (bash->sh-stem src)) => src))
  '("echo \"$(cat <<EOF\n$X\nEOF\n)\"" "echo \"$(cat <<'EOF'\n$X\nEOF\n)\"")
) ;for-each

(check-report)
