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
  (liii gfsh parser)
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

;; gf sh 现为普通外部命令：派生外部 gf 子进程执行脚本文件，
;; 不再在本进程求值。脚本文件不存在时由 run-gfsh-cli 报错返回 1。
(check (sh-stem-eval '(gf "sh" "gfsh_no_such_script.sh.stem")) => 1)
(call-with-output-file "gfsh_gf_script.sh.stem"
  (lambda (p) (write '(echo "from-file") p))
) ;call-with-output-file
(check (sh-stem-eval '(gf "sh" "gfsh_gf_script.sh.stem")) => 0)
(delete-file "gfsh_gf_script.sh.stem")

;; 子 shell：cwd 变化不得外泄，中途抛错也必须恢复（dynamic-wind）
(let ((orig-dir (getcwd)))
  (check (sh-stem-eval '(gfsh (cd "..") (true))) => 0)
  (check (getcwd) => orig-dir)
  ;; 中途报错（非法展开节点）后 cwd 仍须恢复
  (guard (e (#t #f))
    (sh-stem-eval '(gfsh (cd "..") (echo (bad-node "x"))))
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

;; 管道：中途命令失败不短路，退出码取首个失败码（pipefail 语义）；
;; 失败命令的 stdout 仍流向下游，使 head 等下游能照常截断显示。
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

;; 管道成员带 2>&1（(sh-err 'stdout inner)）：该成员的 stderr 应合并进
;; stdout 再喂给下游。run-pipe 不支持 per-stage 重定向，eval-pipe 用
;; run-either 逐级串联并在该级设 :stderr 'stdout 实现。
;; 末端用 sh-out（包在 sh-pipe 外层，成员本身仍为合法命令）落到文件比对。
(check
  (sh-stem-eval
    '(sh-out "gfsh_2and1_out.txt"
       (sh-pipe (sh-err 'stdout
                  (python3 "-c"
                    "import sys; print('OUT-LINE', end=chr(10)); sys.stderr.write('ERR-LINE' + chr(10))"))
         (python3 "-c" "import sys; sys.stdout.write(sys.stdin.read())")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(when (file-exists? "gfsh_2and1_out.txt")
  (call-with-input-file "gfsh_2and1_out.txt"
    (lambda (p)
      (let loop
        ((lines '()))
        (let ((ln (read-line p)))
          (if (eof-object? ln)
            (begin
              ;; 2>&1 合并后，OUT-LINE 与 ERR-LINE 都应在管道里
              ;; （顺序取决于 stdout/stderr 刷新，不固定，故集合断言）。
              (check (length lines) => 2)
              (check (pair? (member "OUT-LINE" lines)) => #t)
              (check (pair? (member "ERR-LINE" lines)) => #t)
            ) ;begin
            (loop (cons ln lines))
          ) ;if
        ) ;let
      ) ;let
    ) ;lambda
  ) ;call-with-input-file
  (delete-file "gfsh_2and1_out.txt")
) ;when

;; 对照：不带 2>&1 时，成员 stderr 不进入管道（仅 stdout 喂下游），
;; 末端文件不含 ERR-LINE。
(check
  (sh-stem-eval '(sh-out "gfsh_2and1_ctrl.txt"
                   (sh-pipe (python3 "-c"
                              "import sys; print('OUT-LINE', end=chr(10)); sys.stderr.write('ERR-LINE' + chr(10))")
                     (python3 "-c"
                       "import sys; sys.stdout.write(sys.stdin.read())")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(when (file-exists? "gfsh_2and1_ctrl.txt")
  (call-with-input-file "gfsh_2and1_ctrl.txt"
    (lambda (p)
      ;; 不带 2>&1：仅 stdout 进管道，文件只有 OUT-LINE 一行。
      (check (read-line p) => "OUT-LINE")
      (check (eof-object? (read-line p)) => #t)
    ) ;lambda
  ) ;call-with-input-file
  (delete-file "gfsh_2and1_ctrl.txt")
) ;when

;; 裸名 2>&1 成员 + 管道：末端直通终端，仅校验退出码。
(check
  (sh-stem-eval '(sh-pipe (sh-err 'stdout
                            (python3 "-c"
                              "import sys; sys.stderr.write('x' + chr(10))"))
                   (python3 "-c" "import sys; sys.stdin.read()"))
  ) ;sh-stem-eval
  =>
  0
) ;check

;; 被其他重定向包裹的管道成员仍拒绝（2>&1 是唯一合法的重定向包裹）。
(check-catch 'value-error
  (sh-stem-eval '(sh-pipe (printf "hi") (sh-out "x.txt" (python3 "-c" "pass"))))
) ;check-catch

;; 回归：gf 始终是普通外部命令，可出现在管道任何位置，
;; 不得报 "管道成员不支持重定向或组合子包裹"。
(check
  (sh-stem-eval '(sh-out "gfsh_gf_pipe_out.txt"
                   (sh-pipe (gf "--version")
                     (python3 "-c"
                       "import sys; sys.stdout.write(sys.stdin.read())")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(when (file-exists? "gfsh_gf_pipe_out.txt")
  (call-with-input-file "gfsh_gf_pipe_out.txt"
    (lambda (p)
      (let ((ln (read-line p)))
        (check (and (string? ln) (> (string-length ln) 0)) => #t)
      ) ;let
    ) ;lambda
  ) ;call-with-input-file
  (delete-file "gfsh_gf_pipe_out.txt")
) ;when

;; 回归：gf sh --help 作为普通外部命令参与管道，应成功退出 0
;; （原报错点：gf sh 被当作特殊形式拒绝进入管道）。
(check
  (sh-stem-eval '(sh-out "gfsh_gf_help_pipe.txt"
                   (sh-pipe (gf "sh" "--help")
                     (python3 "-c"
                       "import sys; sys.stdout.write(sys.stdin.read())")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(when (file-exists? "gfsh_gf_help_pipe.txt")
  (call-with-input-file "gfsh_gf_help_pipe.txt"
    (lambda (p)
      (let ((ln (read-line p)))
        (check (and (string? ln) (> (string-length ln) 0)) => #t)
      ) ;let
    ) ;lambda
  ) ;call-with-input-file
  (delete-file "gfsh_gf_help_pipe.txt")
) ;when

;; gfsh 子shell 标记不是合法管道成员（在本进程求值 stem，
;; 无法映射为子进程命令），仍报可读 value-error。
(check-catch 'value-error
  (sh-stem-eval '(sh-pipe (gfsh (true)) (python3 "-c" "pass")))
) ;check-catch

;; 回归：管道中途失败不短路，返回首个失败级的退出码（stderr 已
;; 实时直通终端，失败级 stdout 仍喂下游）。
(check
  (sh-stem-eval '(sh-out "gfsh_pipe_fail.txt"
                   (sh-pipe (python3 "-c" "import sys; sys.exit(3)")
                     (python3 "-c"
                       "import sys; sys.stdout.write(sys.stdin.read())")))
  ) ;sh-stem-eval
  =>
  3
) ;check

;; 空设备重定向：Windows 没有 /dev/null，按字面路径落盘会在 cwd 下
;; 误建 dev/null 垃圾文件；/dev/null（含大小写变体）与 NUL 应映射为
;; 'discard/'null，命令正常执行且不创建任何文件。Unix 上 /dev/null
;; 是真实设备，同样不产生 cwd 垃圾文件。
(when (file-exists? "dev/null")
  (delete-file "dev/null")
) ;when
(check (sh-stem-eval '(sh-out "/dev/null" (echo "hi"))) => 0)
(check (file-exists? "dev/null") => #f)
(check (sh-stem-eval '(sh-append "/dev/null" (echo "hi"))) => 0)
(check (file-exists? "dev/null") => #f)
(check (sh-stem-eval '(sh-err "/dev/null" (true))) => 0)
(check (file-exists? "dev/null") => #f)
(check (sh-stem-eval '(sh-in "/dev/null" (true))) => 0)
(check (file-exists? "dev/null") => #f)
;; bash 文本入口同样生效（解析层保持字面路径，求值层映射）
(check (sh-stem-eval (bash->sh-stem "echo hi > /dev/null")) => 0)
(check (file-exists? "dev/null") => #f)
;; 大小写变体（Windows 文件系统大小写不敏感）
(check (sh-stem-eval '(sh-out "/DEV/NULL" (echo "hi"))) => 0)
(check (file-exists? "dev/null") => #f)
;; NUL 仅在 Windows 识别为空设备；Unix 上保留普通文件语义
(when (os-windows?)
  (check (sh-stem-eval '(sh-out "NUL" (echo "hi"))) => 0)
  (check (file-exists? "dev/null") => #f)
) ;when
;; 普通文件目标不受影响：数据仍真实落盘
(check (sh-stem-eval '(sh-out "gfsh_null_dev_ctrl.txt" (echo "kept"))) => 0)
(when (file-exists? "gfsh_null_dev_ctrl.txt")
  (call-with-input-file "gfsh_null_dev_ctrl.txt"
    (lambda (p) (check (read-line p) => "kept"))
  ) ;call-with-input-file
  (delete-file "gfsh_null_dev_ctrl.txt")
) ;when

(check-report)
