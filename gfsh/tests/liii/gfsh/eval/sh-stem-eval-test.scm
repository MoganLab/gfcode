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
  (liii string)
  (liii path)
  (liii tempfile)
  (liii gfsh eval)
  (liii gfsh parser)
  (liii gfsh state)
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
(check (sh-stem-eval '(sh-group (true) (false) (true))) => 0)

;; 条件
(check (sh-stem-eval '(sh-if (true) (echo "then-branch") (echo "else-branch")))
  =>
  0
) ;check
(check (sh-stem-eval '(sh-if (false) (echo "then-branch") (echo "else-branch")))
  =>
  0
) ;check
;; elif 链执行测试见 sh-if-elif-eval-test.scm（本文件行数受限）

;; 变量与循环
(check (sh-stem-eval '(sh-set "TEST_FOO" "bar")) => 0)
(check
  (sh-stem-eval '(sh-for "item" (sh-list "1" "2") (echo (sh-ref "item"))))
  =>
  0
) ;check

;; while 循环执行层报错测试见 sh-while-eval-test.scm（本文件行数受限）

;; 外部命令：退出码与输出重定向
;; true/false 作为外部命令时也返回正确退出码（这里由内建短路，
;; 主要验证外部命令派生路径不报错）
(check (sh-stem-eval '(sh-seq (true) (true))) => 0)

;; 外部命令输出重定向到文件后，文件应包含子进程 stdout，
;; 间接验证外部命令派生与 :stdout 重定向链路完整。
(with-temp-file
  (lambda (out)
    (check
      (sh-stem-eval (list 'sh-out out '(sh-seq (true) (printf "ext-out\n"))))
      =>
      0
    ) ;check
    (check (file-exists? out) => #t)
    (check (call-with-input-file out (lambda (p) (read-line p))) => "ext-out")
  ) ;lambda
  "gfsh-ext-out-"
  ".txt"
) ;with-temp-file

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

;; gf 作为普通外部命令的派生行为（gf sh 脚本文件、管道成员）见
;; gf-external-command-test.scm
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

;; 命令分组在当前 shell 求值：cd 与变量变更保留，子 shell 则隔离 cwd
(let ((orig-dir (getcwd)))
  (check (sh-stem-eval '(sh-group (cd "..") (sh-set "GFSH_GROUP_VAR" "kept")))
    =>
    0
  ) ;check
  (check (string=? (getcwd) orig-dir) => #f)
  (check (sh-var-ref "GFSH_GROUP_VAR") => "kept")
  (chdir orig-dir)
) ;let

(check
  (with-output-to-string
    (lambda ()
      (check (sh-stem-eval (bash->sh-stem "{ echo one; echo two; }")) => 0)
    ) ;lambda
  ) ;with-output-to-string
  =>
  "one\ntwo\n"
) ;check

(with-temp-dir
  (lambda (dir)
    (let ((group-out (path->string (path-join dir "group.txt")))
          (redir-var (path->string (path-join dir "var.txt")))
          (echo-redir (path->string (path-join dir "echo.txt")))
          (cmd-subst (path->string (path-join dir "subst.txt")))
          (cmd-nested (path->string (path-join dir "nested.txt")))
          (cmd-builtin (path->string (path-join dir "builtin.txt")))
          (env-out (path->string (path-join dir "env.txt")))
          (pipe-out (path->string (path-join dir "pipe.txt")))
          (type-out (path->string (path-join dir "type.txt")))
          (type-subst (path->string (path-join dir "type-subst.txt")))
          (out-2and1 (path->string (path-join dir "2and1.txt")))
          (ctrl-2and1 (path->string (path-join dir "2and1-ctrl.txt")))
          (stage-redir (path->string (path-join dir "stage.txt")))
          (stage-redir-inner (path->string (path-join dir "stage-inner.txt")))
          (pipe-fail (path->string (path-join dir "pipe-fail.txt")))
          (null-dev-ctrl (path->string (path-join dir "null-ctrl.txt")))
         ) ;
      ;; 整组重定向：两条内建命令的输出都必须写入文件
      (check
        (sh-stem-eval (bash->sh-stem (string-append "{ echo group-one; printf group-external; echo group-two; } > \""
                                       (string-replace group-out "\\" "/")
                                       "\""
                                     ) ;string-append
                      ) ;bash->sh-stem
        ) ;sh-stem-eval
        =>
        0
      ) ;check
      (call-with-input-file group-out
        (lambda (p)
          (check (read-line p) => "group-one")
          (check (read-line p) => "group-externalgroup-two")
        ) ;lambda
      ) ;call-with-input-file

      ;; 重定向目标展开：> $FNAME 必须写入展开后的文件，而非字面量 $FNAME
      (check
        (sh-stem-eval (list 'sh-seq
                        (list 'sh-set "GFSH_FNAME" redir-var)
                        '(sh-out (sh-ref "GFSH_FNAME") (printf "var-target"))
                      ) ;list
        ) ;sh-stem-eval
        =>
        0
      ) ;check
      (check (file-exists? redir-var) => #t)
      (check (call-with-input-file redir-var (lambda (p) (read-line p)))
        =>
        "var-target"
      ) ;check

      ;; 内建 echo 的重定向：不得静默丢弃，数据必须落盘（含追加模式）
      (check (sh-stem-eval (list 'sh-out echo-redir '(echo "hi"))) => 0)
      (check (file-exists? echo-redir) => #t)
      (check (call-with-input-file echo-redir (lambda (p) (read-line p))) => "hi")
      (check (sh-stem-eval (list 'sh-append echo-redir '(echo "more"))) => 0)
      (call-with-input-file echo-redir
        (lambda (p) (check (read-line p) => "hi") (check (read-line p) => "more"))
      ) ;call-with-input-file

      ;; 命令替换（sh-cmd）：内存捕获 stdout，不再经由 cwd 下的临时文件。
      ;; 通过「替换输出重定向到文件」间接验证求值链路与捕获内容。
      (check
        (sh-stem-eval
          (list 'sh-out
            cmd-subst
            '(printf (sh-concat (sh-cmd (printf "subst-out")) "\n"))
          ) ;list
        ) ;sh-stem-eval
        =>
        0
      ) ;check
      (check (file-exists? cmd-subst) => #t)
      (check (call-with-input-file cmd-subst (lambda (p) (read-line p)))
        =>
        "subst-out"
      ) ;check

      ;; 嵌套替换：旧临时文件方案同秒同名冲突会丢失内层输出（X--Y），
      ;; 内存捕获后应完整保留；尾部换行按 bash 语义剔除（X-inner-Y 而非 X-inner\n-Y）。
      (check
        (sh-stem-eval
          (list 'sh-out
            cmd-nested
            '(printf (sh-concat "X-"
                       (sh-cmd (echo (sh-cmd (printf "inner"))))
                       "-Y\n"))
          ) ;list
        ) ;sh-stem-eval
        =>
        0
      ) ;check
      (check (call-with-input-file cmd-nested (lambda (p) (read-line p)))
        =>
        "X-inner-Y"
      ) ;check

      ;; 内建命令的替换（echo）同样可捕获
      (check
        (sh-stem-eval
          (list 'sh-out cmd-builtin '(printf (sh-concat (sh-cmd (echo "built-in"))
                                               "\n")))
        ) ;sh-stem-eval
        =>
        0
      ) ;check
      (check (call-with-input-file cmd-builtin (lambda (p) (read-line p)))
        =>
        "built-in"
      ) ;check

      ;; env 前缀赋值：KEY=VAL 必须经 :env 传给子进程（spec 4.5），
      ;; 不得静默丢弃，也不得污染宿主环境。用重定向到文件验证子进程可见性。
      (check (sh-stem-eval (list 'sh-out
                             env-out
                             '(env "GFSH_ENV_TEST=envval" "python3" "-c"
                                "import os,sys; sys.stdout.write(os.environ.get('GFSH_ENV_TEST','MISSING'))")
                           ) ;list
             ) ;sh-stem-eval
        =>
        0
      ) ;check
      (check (call-with-input-file env-out (lambda (p) (read-line p))) => "envval")

      ;; 管道：中途命令失败不短路，退出码取首个失败码（pipefail 语义）；
      ;; 失败命令的 stdout 仍流向下游，使 head 等下游能照常截断显示。
      (check (sh-stem-eval '(sh-pipe (true) (false))) => 1)
      (check (sh-stem-eval '(sh-pipe (false) (true))) => 1)
      ;; 管道 + stdout 重定向：返回必须是整数退出码（非 Either），
      ;; 且末端 stdout 真实写入目标文件，sh-and 等组合子不致崩溃。
      (check
        (sh-stem-eval
          (list 'sh-and
            (list 'sh-out
              pipe-out
              '(sh-pipe (printf "pipe-data")
                 (python3 "-c" "import sys; sys.stdout.write(sys.stdin.read())"))
            ) ;list
            '(true)
          ) ;list
        ) ;sh-stem-eval
        =>
        0
      ) ;check
      (check (call-with-input-file pipe-out (lambda (p) (read-line p)))
        =>
        "pipe-data"
      ) ;check

      ;; 内建 type：执行、输出重定向与命令替换
      (check (sh-stem-eval (list 'sh-out type-out '(type "cd"))) => 0)
      (check (call-with-input-file type-out (lambda (p) (read-line p)))
        =>
        "cd is a shell builtin"
      ) ;check
      (check
        (sh-stem-eval
          (list 'sh-out type-subst '(printf (sh-concat (sh-cmd (type "-t"
                                                                 "echo"))
                                              "\n")))
        ) ;sh-stem-eval
        =>
        0
      ) ;check
      (check (call-with-input-file type-subst (lambda (p) (read-line p)))
        =>
        "builtin"
      ) ;check

      ;; 管道成员带 2>&1（(sh-err 'stdout inner)）：该成员的 stderr 应合并进
      ;; stdout 再喂给下游。run-pipe 不支持 per-stage 重定向，eval-pipe 用
      ;; run-either 逐级串联并在该级设 :stderr 'stdout 实现。
      ;; 末端用 sh-out（包在 sh-pipe 外层，成员本身仍为合法命令）落到文件比对。
      (check
        (sh-stem-eval
          (list 'sh-out
            out-2and1
            '(sh-pipe (sh-err 'stdout
                        (python3 "-c"
                          "import sys; print('OUT-LINE', end=chr(10)); sys.stderr.write('ERR-LINE' + chr(10))"))
               (python3 "-c" "import sys; sys.stdout.write(sys.stdin.read())"))
          ) ;list
        ) ;sh-stem-eval
        =>
        0
      ) ;check
      (call-with-input-file out-2and1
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

      ;; 对照：不带 2>&1 时，成员 stderr 不进入管道（仅 stdout 喂下游），
      ;; 末端文件不含 ERR-LINE。
      (check
        (sh-stem-eval (list 'sh-out
                        ctrl-2and1
                        '(sh-pipe (python3 "-c"
                                    "import sys; print('OUT-LINE', end=chr(10)); sys.stderr.write('ERR-LINE' + chr(10))")
                           (python3 "-c"
                             "import sys; sys.stdout.write(sys.stdin.read())"))
                      ) ;list
        ) ;sh-stem-eval
        =>
        0
      ) ;check
      (call-with-input-file ctrl-2and1
        (lambda (p)
          ;; 不带 2>&1：仅 stdout 进管道，文件只有 OUT-LINE 一行。
          (check (read-line p) => "OUT-LINE")
          (check (eof-object? (read-line p)) => #t)
        ) ;lambda
      ) ;call-with-input-file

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

      ;; 成员自带 stdout 重定向（bash 的 a | b > f）：该级 stdout 落文件，
      ;; 不再进管道。per-stage 重定向的完整用例见
      ;; sh-pipe-redirect-test.scm。
      (check
        (sh-stem-eval
          (list 'sh-out
            stage-redir
            (list 'sh-pipe
              '(printf "hi")
              (list 'sh-out
                stage-redir-inner
                '(python3 "-c" "import sys; sys.stdout.write(sys.stdin.read())")
              ) ;list
            ) ;list
          ) ;list
        ) ;sh-stem-eval
        =>
        0
      ) ;check
      (check (call-with-input-file stage-redir-inner (lambda (p) (read-line p)))
        =>
        "hi"
      ) ;check

      ;; gfsh 子shell 标记不是合法管道成员（在本进程求值 stem，
      ;; 无法映射为子进程命令），仍报可读 value-error。
      (check-catch 'value-error
        (sh-stem-eval '(sh-pipe (gfsh (true)) (python3 "-c" "pass")))
      ) ;check-catch

      ;; 回归：管道中途失败不短路，返回首个失败级的退出码（stderr 已
      ;; 实时直通终端，失败级 stdout 仍喂下游）。
      (check
        (sh-stem-eval (list 'sh-out
                        pipe-fail
                        '(sh-pipe (python3 "-c" "import sys; sys.exit(3)")
                           (python3 "-c"
                             "import sys; sys.stdout.write(sys.stdin.read())"))
                      ) ;list
        ) ;sh-stem-eval
        =>
        3
      ) ;check

      ;; 空设备重定向：Windows 没有 /dev/null，按字面路径落盘会在 cwd 下
      ;; 误建 dev/null 垃圾文件；/dev/null（含大小写变体）与 NUL 应映射为
      ;; 'discard/'null，命令正常执行且不创建任何文件。Unix 上 /dev/null
      ;; 是真实设备，同样不产生 cwd 垃圾文件。
      (let ((orig-dir (getcwd)))
        (dynamic-wind (lambda () (chdir dir))
          (lambda ()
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
          ) ;lambda
          (lambda () (chdir orig-dir))
        ) ;dynamic-wind
      ) ;let

      ;; 普通文件目标不受影响：数据仍真实落盘
      (check (sh-stem-eval (list 'sh-out null-dev-ctrl '(echo "kept"))) => 0)
      (check (call-with-input-file null-dev-ctrl (lambda (p) (read-line p)))
        =>
        "kept"
      ) ;check
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
