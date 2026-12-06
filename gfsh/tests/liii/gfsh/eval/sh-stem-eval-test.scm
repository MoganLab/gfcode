;; sh-stem-eval
;; 执行 sh-stem AST 语法树。
;;
;; 语法
;; ----
;; (sh-stem-eval stem)
;;
;; 参数
;; ----
;; stem : pair?
;; 待执行的 sh-stem AST 语法树。
;;
;; 返回值
;; -----
;; integer?
;; 执行的退出码（0 表示成功，非 0 表示失败）。

(import (scheme base)
  (scheme file)
  (scheme read)
  (liii check)
  (liii os)
  (liii gfsh eval)
) ;import

(check-set-mode! 'report-failed)

;; 基础内建与退出码
(check (sh-stem-eval '(true)) => 0)
(check (sh-stem-eval '(false)) => 1)
(check (sh-stem-eval '(noop)) => 0)
;; 畸形 stem（非 pair）：可读 value-error 而非静默返回成功
(check-catch 'value-error (sh-stem-eval "garbage"))
(check-catch 'value-error (sh-stem-eval 42))
(check (sh-stem-eval '(echo "gfsh eval test")) => 0)

;; 组合子
(check (sh-stem-eval '(sh-and (true) (true))) => 0)
(check (sh-stem-eval '(sh-and (true) (false))) => 1)
(check (sh-stem-eval '(sh-or (false) (true))) => 0)
(check (sh-stem-eval '(sh-or (false) (false))) => 1)
(check (sh-stem-eval '(sh-not (true))) => 1)
(check (sh-stem-eval '(sh-not (false))) => 0)
(check (sh-stem-eval '(sh-seq (true) (false) (true))) => 0)

;; 条件
(check (sh-stem-eval '(sh-if (true) (echo "then-branch") (echo "else-branch")))
  =>
  0
) ;check
(check (sh-stem-eval '(sh-if (false) (echo "then-branch") (echo "else-branch")))
  =>
  0
) ;check

;; 变量与循环
(check (sh-stem-eval '(sh-set "TEST_FOO" "bar")) => 0)
(check
  (sh-stem-eval '(sh-for "item" (sh-list "1" "2") (echo (sh-ref "item"))))
  =>
  0
) ;check

;; 安全拦截：执行包含 rm 的 AST 必须报错被拒
(check-catch 'security-error (sh-stem-eval '(rm "some_file.txt")))
(check-catch 'security-error (sh-stem-eval '(sh-and (true) (rm "test"))))

;; 外部命令：退出码与输出重定向
;; true/false 作为外部命令时也返回正确退出码（这里由内建短路，
;; 主要验证外部命令派生路径不报错）
(check (sh-stem-eval '(sh-seq (true) (true))) => 0)

;; 外部命令输出重定向到文件后，文件应包含子进程 stdout，
;; 间接验证外部命令派生与 :stdout 重定向链路完整。
(check
  (sh-stem-eval '(sh-out "gfsh_ext_out.txt"
                   (sh-seq (true) (printf "ext-out\n"))))
  =>
  0
) ;check
(check (file-exists? "gfsh_ext_out.txt") => #t)
(when (file-exists? "gfsh_ext_out.txt")
  (call-with-input-file "gfsh_ext_out.txt"
    (lambda (p) (check (read-line p) => "ext-out"))
  ) ;call-with-input-file
  (delete-file "gfsh_ext_out.txt")
) ;when

;; cd 内建：失败时返回退出码 1 而非抛错崩溃，组合子兑底分支可达。
(let ((orig-dir (getcwd)))
  (check (sh-stem-eval '(cd "gfsh_no_such_dir_xyz")) => 1)
  (check (sh-stem-eval '(sh-or (cd "gfsh_no_such_dir_xyz") (true))) => 0)
  (check (sh-stem-eval '(sh-and (cd "gfsh_no_such_dir_xyz") (true))) => 1)
  (check (sh-stem-eval '(sh-if (cd "gfsh_no_such_dir_xyz") (false) (true))) => 0)
  ;; 失败的 cd 不应改变当前目录
  (check (getcwd) => orig-dir)
  ;; 成功的 cd 返回 0 并真实切换目录，随后恢复
  (check (sh-stem-eval (list 'cd (os-temp-dir))) => 0)
  (chdir orig-dir)
  (check (getcwd) => orig-dir)
) ;let

;; sh-bg：简单命令异步派生立即返回 0；组合子（spec 4.4 的 A && B &）
;; 整体后台执行，不再在展开阶段抛 unknown arg expansion node
(check (sh-stem-eval '(sh-bg (true))) => 0)
(check
  (sh-stem-eval '(sh-bg (sh-and (true) (true))))
  =>
  0
) ;check
(check-catch 'value-error (sh-stem-eval '(sh-bg "not-a-node")))

;; gf sh 脚本文件形态（spec 5.1）：文件存在则执行，不存在报错返回 1，
;; 不得把文件路径当非 pair 节点静默返回成功
(check (sh-stem-eval '(gf "sh" "gfsh_no_such_script.sh.stem")) => 1)
(call-with-output-file "gfsh_gf_script.sh.stem"
  (lambda (p) (write '(echo "from-file") p))
) ;call-with-output-file
(check (sh-stem-eval '(gf "sh" "gfsh_gf_script.sh.stem")) => 0)
(delete-file "gfsh_gf_script.sh.stem")

;; 子 shell：cwd 变化不得外泄，中途抛错也必须恢复（dynamic-wind）
(let ((orig-dir (getcwd)))
  (check (sh-stem-eval '(gf "sh" (cd "..") (true))) => 0)
  (check (getcwd) => orig-dir)
  ;; 中途报错（非法展开节点）后 cwd 仍须恢复
  (guard (e (#t #f))
    (sh-stem-eval '(gf "sh" (cd "..") (echo (bad-node "x"))))
  ) ;guard
  (check (getcwd) => orig-dir)
) ;let

;; 重定向目标展开：> $FNAME 必须写入展开后的文件，而非字面量 $FNAME
(check
  (sh-stem-eval '(sh-seq (sh-set "GFSH_FNAME" "gfsh_redir_var.txt")
                   (sh-out (sh-ref "GFSH_FNAME") (printf "var-target")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(check (file-exists? "gfsh_redir_var.txt") => #t)
(when (file-exists? "gfsh_redir_var.txt")
  (call-with-input-file "gfsh_redir_var.txt"
    (lambda (p) (check (read-line p) => "var-target"))
  ) ;call-with-input-file
  (delete-file "gfsh_redir_var.txt")
) ;when

;; 内建 echo 的重定向：不得静默丢弃，数据必须落盘（含追加模式）
(check (sh-stem-eval '(sh-out "gfsh_echo_redir.txt" (echo "hi"))) => 0)
(check (file-exists? "gfsh_echo_redir.txt") => #t)
(when (file-exists? "gfsh_echo_redir.txt")
  (call-with-input-file "gfsh_echo_redir.txt"
    (lambda (p) (check (read-line p) => "hi"))
  ) ;call-with-input-file
  (check (sh-stem-eval '(sh-append "gfsh_echo_redir.txt" (echo "more"))) => 0)
  (call-with-input-file "gfsh_echo_redir.txt"
    (lambda (p) (check (read-line p) => "hi") (check (read-line p) => "more"))
  ) ;call-with-input-file
  (delete-file "gfsh_echo_redir.txt")
) ;when

;; 命令替换（sh-cmd）：内存捕获 stdout，不再经由 cwd 下的临时文件。
;; 通过「替换输出重定向到文件」间接验证求值链路与捕获内容。
(check
  (sh-stem-eval
    '(sh-out "gfsh_cmd_subst_out.txt"
       (printf (sh-concat (sh-cmd (printf "subst-out")) "\n")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(check (file-exists? "gfsh_cmd_subst_out.txt") => #t)
(when (file-exists? "gfsh_cmd_subst_out.txt")
  (call-with-input-file "gfsh_cmd_subst_out.txt"
    (lambda (p) (check (read-line p) => "subst-out"))
  ) ;call-with-input-file
  (delete-file "gfsh_cmd_subst_out.txt")
) ;when

;; 嵌套替换：旧临时文件方案同秒同名冲突会丢失内层输出（X--Y），
;; 内存捕获后应完整保留；尾部换行按 bash 语义剔除（X-inner-Y 而非 X-inner\n-Y）。
(check
  (sh-stem-eval
    '(sh-out "gfsh_cmd_nested_out.txt"
       (printf (sh-concat "X-" (sh-cmd (echo (sh-cmd (printf "inner")))) "-Y\n")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(when (file-exists? "gfsh_cmd_nested_out.txt")
  (call-with-input-file "gfsh_cmd_nested_out.txt"
    (lambda (p) (check (read-line p) => "X-inner-Y"))
  ) ;call-with-input-file
  (delete-file "gfsh_cmd_nested_out.txt")
) ;when

;; 内建命令的替换（echo）同样可捕获
(check
  (sh-stem-eval
    '(sh-out "gfsh_cmd_builtin_out.txt"
       (printf (sh-concat (sh-cmd (echo "built-in")) "\n")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(when (file-exists? "gfsh_cmd_builtin_out.txt")
  (call-with-input-file "gfsh_cmd_builtin_out.txt"
    (lambda (p) (check (read-line p) => "built-in"))
  ) ;call-with-input-file
  (delete-file "gfsh_cmd_builtin_out.txt")
) ;when

;; env 前缀赋值：KEY=VAL 必须经 :env 传给子进程（spec 4.5），
;; 不得静默丢弃，也不得污染宿主环境。用重定向到文件验证子进程可见性。
(check (sh-stem-eval '(sh-out "gfsh_env_out.txt"
                        (env "GFSH_ENV_TEST=envval" "python3" "-c"
                          "import os,sys; sys.stdout.write(os.environ.get('GFSH_ENV_TEST','MISSING'))"))
       ) ;sh-stem-eval
  =>
  0
) ;check
(when (file-exists? "gfsh_env_out.txt")
  (call-with-input-file "gfsh_env_out.txt"
    (lambda (p) (check (read-line p) => "envval"))
  ) ;call-with-input-file
  (delete-file "gfsh_env_out.txt")
) ;when

;; 管道：run-pipe 对中间命令失败会短路返回其错误，
;; 退出码取自失败的中间命令（遵循 (liii subprocess) run-pipe 语义）。
(check (sh-stem-eval '(sh-pipe (true) (false))) => 1)
(check (sh-stem-eval '(sh-pipe (false) (true))) => 1)

;; 管道 + stdout 重定向：返回必须是整数退出码（非 Either），
;; 且末端 stdout 真实写入目标文件，sh-and 等组合子不致崩溃。
(check
  (sh-stem-eval
    '(sh-and (sh-out "gfsh_pipe_out.txt"
               (sh-pipe (printf "pipe-data")
                 (python3 "-c" "import sys; sys.stdout.write(sys.stdin.read())")))
       (true))
  ) ;sh-stem-eval
  =>
  0
) ;check
(when (file-exists? "gfsh_pipe_out.txt")
  (call-with-input-file "gfsh_pipe_out.txt"
    (lambda (p) (check (read-line p) => "pipe-data"))
  ) ;call-with-input-file
  (delete-file "gfsh_pipe_out.txt")
) ;when

;; 交互 stdin 拦截：无显式输入时，实际读取交互 stdin 的命令报 io-error，
;; 错误文案含禁止原样重试与管道/重定向/命令专属选项的恢复建议，
;; 不暴露 sh-in、stem 等内部术语。

(define gfsh-stdin-msg
  (string-append "gfsh: interactive stdin is disabled to prevent indefinite blocking in the agent bash tool.\n"
    "Do not retry unchanged; provide input using a pipe or input redirection, or use a\n"
    "command-specific option such as `sudo -n` or `apt-get -y`, then retry."
  ) ;string-append
) ;define

(check-catch 'io-error
  (sh-stem-eval '(python3 "-c" "import sys; sys.stdin.read()"))
) ;check-catch

;; R7RS guard：io-error 条件为 <error-object>，文案由 error-object-message
;; 提取；含禁止原样重试与恢复建议，不暴露内部术语。

(define gfsh-stdin-cond
  (guard (e (#t e))
    (sh-stem-eval '(python3 "-c" "import sys; sys.stdin.read()"))
  ) ;guard
) ;define
(check (error-object? gfsh-stdin-cond) => #t)
(check (error-object-message gfsh-stdin-cond) => gfsh-stdin-msg)

;; 不读取 stdin 的命令不受影响：git status / ls 正常执行。
(check (sh-stem-eval '(sh-out "gfsh_stdin_noread.txt" (git "--version"))) => 0)
(check (file-exists? "gfsh_stdin_noread.txt") => #t)
(delete-file "gfsh_stdin_noread.txt")
(check (sh-stem-eval '(sh-out "gfsh_stdin_ls.txt" (ls))) => 0)
(delete-file "gfsh_stdin_ls.txt")

;; 未触发限制的外部命令失败：退出码与 stderr 原样保留，不改写为 I/O 异常。
(check (sh-stem-eval '(sh-err "gfsh_stdin_fail_err.txt"
                        (sh "-c" "echo original-stderr >&2; exit 3"))
       ) ;sh-stem-eval
  =>
  3
) ;check
(check (call-with-input-file "gfsh_stdin_fail_err.txt" read-line)
  =>
  "original-stderr"
) ;check
(delete-file "gfsh_stdin_fail_err.txt")

;; 显式 stdin 文件与 heredoc 不受默认隔离影响。
(call-with-output-file "gfsh_stdin_source.txt"
  (lambda (p) (display "file-data" p))
) ;call-with-output-file
(check
  (sh-stem-eval '(sh-out "gfsh_stdin_file_out.txt"
                   (sh-in "gfsh_stdin_source.txt"
                     (python3 "-c"
                       "import sys; sys.stdout.write(sys.stdin.read())")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(check (call-with-input-file "gfsh_stdin_file_out.txt" read-line)
  =>
  "file-data"
) ;check
(delete-file "gfsh_stdin_source.txt")
(delete-file "gfsh_stdin_file_out.txt")
(check
  (sh-stem-eval '(sh-out "gfsh_stdin_heredoc_out.txt"
                   (sh-in (sh-heredoc "heredoc-data")
                     (python3 "-c"
                       "import sys; sys.stdout.write(sys.stdin.read())")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(check (call-with-input-file "gfsh_stdin_heredoc_out.txt" read-line)
  =>
  "heredoc-data"
) ;check
(delete-file "gfsh_stdin_heredoc_out.txt")

;; 多级管道：只有首级面向宿主的输入端受限，B/C 从上一级 stdout 正常读取；
;; 大输出（超过管道缓冲区）不死锁，并发传递。
(check
  (sh-stem-eval '(sh-out "gfsh_pipe_multi.txt"
                   (sh-pipe (printf "p\nq\n")
                     (python3 "-c"
                       "import sys; sys.stdout.write(sys.stdin.read())")
                     (python3 "-c"
                       "import sys; sys.stdout.write(sys.stdin.read())")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(check (call-with-input-file "gfsh_pipe_multi.txt" read-line) => "p")
(delete-file "gfsh_pipe_multi.txt")

(check
  (sh-stem-eval '(sh-out "gfsh_pipe_big.txt"
                   (sh-pipe (python3 "-c" "print('x' * 200000)")
                     (python3 "-c"
                       "import sys; print(len(sys.stdin.read().strip()))")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(check (call-with-input-file "gfsh_pipe_big.txt" read-line) => "200000")
(delete-file "gfsh_pipe_big.txt")

;; 首级实际读取交互 stdin：同样报 io-error（而非挂起或静默 EOF）。
(check-catch 'io-error
  (sh-stem-eval '(sh-pipe (python3 "-c" "import sys; sys.stdin.read()")
                   (python3 "-c" "import sys; sys.stdin.read()"))
  ) ;sh-stem-eval
) ;check-catch

;; 被重定向包裹的管道成员：报可读 value-error 而非展开阶段崩溃
(check-catch 'value-error
  (sh-stem-eval '(sh-pipe (printf "hi") (sh-out "x.txt" (python3 "-c" "pass"))))
) ;check-catch

;; 内建 type：执行、输出重定向与命令替换
(check (sh-stem-eval '(sh-out "gfsh_type_out.txt" (type "cd"))) => 0)
(when (file-exists? "gfsh_type_out.txt")
  (call-with-input-file "gfsh_type_out.txt"
    (lambda (p) (check (read-line p) => "cd is a shell builtin"))
  ) ;call-with-input-file
  (delete-file "gfsh_type_out.txt")
) ;when

(check
  (sh-stem-eval
    '(sh-out "gfsh_type_subst.txt"
       (printf (sh-concat (sh-cmd (type "-t" "echo")) "\n")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(when (file-exists? "gfsh_type_subst.txt")
  (call-with-input-file "gfsh_type_subst.txt"
    (lambda (p) (check (read-line p) => "builtin"))
  ) ;call-with-input-file
  (delete-file "gfsh_type_subst.txt")
) ;when

(check-report)
