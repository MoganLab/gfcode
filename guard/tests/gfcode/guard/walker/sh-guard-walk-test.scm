;; sh-guard-walk
;; 遍历 sh-stem，返回静态命令调用及动态参数标记，不执行命令或展开变量。
;; 同时提取重定向写目标（相对 cwd 或当前 cd 跟踪解析为绝对路径）、跟踪
;; 变量赋值与 cd，以便路径规则对 bash 重定向写入生效。
;;
;; 语法
;; ----
;; (sh-guard-walk ast (cwd "."))
;;
;; 参数
;; ----
;; ast : pair?
;; bash->sh-stem 产生的 sh-stem。
;;
;; cwd : string?
;; 可选工作目录，用于解析相对写目标与 cd 跟踪；缺省 "."。
;;
;; 返回值
;; ----
;; list?
;; 每项为 command、args、dynamic-command?、dynamic-args?、write-target 关联
;; 列表。write-target 为 #f 表示无写操作（普通命令、/dev/null、2>&1），
;; 为绝对路径字符串表示确定的写目标，为 'unknown-write-target 表示无法
;; 静态确定（动态变量/命令替换/cd 不可定）。多重重定向的每个写目标独立
;; 展开为一条 invocation。命令头为 ~ 或 ~/path 时取词面路径作为 command，
;; 策略仍按 basename 匹配。其余动态命令名（$VAR、$(...)）、非法节点和
;; 非法动态词抛 sh-guard-analysis-error。

(import (scheme base) (liii check) (liii gfsh parser) (gfcode guard walker))
(check-set-mode! 'report-failed)

(define (field invocation key)
  (cdr (assq key invocation))
) ;define

(let ((calls (sh-guard-walk (bash->sh-stem "git status"))))
  (check (length calls) => 1)
  (check (field (car calls) 'command) => "git")
  (check (field (car calls) 'args) => '("status"))
  (check (field (car calls) 'dynamic-args?) => #f)
) ;let

(let ((calls (sh-guard-walk (bash->sh-stem "echo \"Hello World\""))))
  (check (field (car calls) 'args) => '("Hello World"))
) ;let

(check (length (sh-guard-walk (bash->sh-stem "true && false || echo ok"))) => 3)
(check (length (sh-guard-walk (bash->sh-stem "echo ok | cat && git status")))
  =>
  3
) ;check
(check (length (sh-guard-walk (bash->sh-stem "if true; then echo yes; else echo no; fi"))
       ) ;length
  =>
  3
) ;check
(check (length (sh-guard-walk (bash->sh-stem "(echo one) &"))) => 1)
(check (length (sh-guard-walk (bash->sh-stem "{ echo one; echo two; }"))) => 2)
;; for 按每个列表项分析体：循环变量绑定到各静态项，两项 -> 两条调用。
(check (length (sh-guard-walk (bash->sh-stem "for x in a b; do echo $x; done")))
  =>
  2
) ;check
;; while 循环：guard 需遍历条件与循环体中的命令（不再整条拦截）
(check (length (sh-guard-walk (bash->sh-stem "while true; do echo 1; done")))
  =>
  2
) ;check
(check (length (sh-guard-walk (bash->sh-stem "while read line; do echo $line; done")))
  =>
  2
) ;check
;; while 内的危险命令仍能被 guard 分析（不因 while 被拦截而漏检）
;; 第一个是 cond 中的 true，第二个才是 body 中的 rm
(check
  (field (cadr (sh-guard-walk (bash->sh-stem "while true; do rm -rf /; done")))
    'command
  ) ;field
  =>
  "rm"
) ;check
(check (length (sh-guard-walk (bash->sh-stem "echo $(date)"))) => 2)
(check (length (sh-guard-walk (bash->sh-stem "echo hi > out.txt"))) => 1)
(check (length (sh-guard-walk (bash->sh-stem "echo hi > $(mktemp)"))) => 2)
(check (length (sh-guard-walk (bash->sh-stem "echo hi 2>&1"))) => 1)
(check (length (sh-guard-walk (bash->sh-stem "echo hi 2>err.log 2>&1"))) => 1)
(check (length (sh-guard-walk (bash->sh-stem "echo hi | head -1 2>&1"))) => 2)
(check (length (sh-guard-walk (bash->sh-stem "printf 'simple echo\\n' | head -1 2>&1"))
       ) ;length
  =>
  2
) ;check
(check (length (sh-guard-walk (bash->sh-stem "cat <<'EOF'\necho data\nEOF")))
  =>
  1
) ;check
(check (length (sh-guard-walk (bash->sh-stem "FOO=bar git status"))) => 1)
(check
  (field (car (sh-guard-walk (bash->sh-stem "env FOO=bar git status"))) 'command)
  =>
  "git"
) ;check
;; env 终止性选项（--version/--help）：env 打印后直接退出，不执行任何
;; 子命令，因此 guard 无可执行的子命令可分析，返回空调用。只认跨实现
;; （GNU/uutils）通用的长形式，短形式 -V/-h 在 GNU env 上不存在。
(check (sh-guard-walk (bash->sh-stem "env --version")) => '())
(check (sh-guard-walk (bash->sh-stem "env --help")) => '())
;; 终止性选项后的子命令同样不会被执行，应被忽略。
(check (sh-guard-walk (bash->sh-stem "env --version git status")) => '())
;; 终止性选项不影响随后作为子命令的正常解析（git --version）。
(check
  (field (car (sh-guard-walk (bash->sh-stem "env git --version"))) 'command)
  =>
  "git"
) ;check
;; 未知 - 选项仍按 fail-closed 拒绝。
(check-catch 'sh-guard-analysis-error
  (sh-guard-walk (bash->sh-stem "env --unknown-opt"))
) ;check-catch
(check
  (field (car (sh-guard-walk (bash->sh-stem "echo $VALUE"))) 'dynamic-args?)
  =>
  #t
) ;check
;; 命令头波浪号展开：~/bin/tool 取词面路径作为命令名（~ 保留），
;; 不再对整条命令 fail-closed；策略按 basename 匹配仍精确生效。
(let ((calls (sh-guard-walk (bash->sh-stem "~/git/goldfish/bin/gf --version"))))
  (check (length calls) => 1)
  (check (field (car calls) 'command) => "~/git/goldfish/bin/gf")
  (check (field (car calls) 'args) => '("--version"))
  (check (field (car calls) 'dynamic-args?) => #f)
) ;let
(check
  (field (car (sh-guard-walk (bash->sh-stem "~"))) 'command)
  =>
  "~"
) ;check
;; 参数位的 ~/path 仍是动态词（与 $VAR 同类展开语义）
(check
  (field (car (sh-guard-walk (bash->sh-stem "echo ~/x"))) 'dynamic-args?)
  =>
  #t
) ;check
;; 混合动态头（~/$VAR/tool）无法静态得知命令身份，仍拒绝分析
(check-catch 'sh-guard-analysis-error
  (sh-guard-walk '((sh-concat (sh-tilde) "/" (sh-ref "BIN") "/tool")))
) ;check-catch
;; 非波浪号的动态拼接头（$VAR/tool）同样拒绝
(check-catch 'sh-guard-analysis-error
  (sh-guard-walk '((sh-concat (sh-ref "BIN") "/tool")))
) ;check-catch

(check-catch 'sh-guard-analysis-error (sh-guard-walk '(sh-cmd (echo))))
(check-catch 'sh-guard-analysis-error
  (sh-guard-walk '((sh-ref "CMD") "status"))
) ;check-catch

;; 进程替换 <(...)：sh-proc-in 内部命令被递归安全分析，
;; 其展开值是 /dev/fd/NN 动态路径，故外层命令参数为动态。
(let ((calls (sh-guard-walk (bash->sh-stem "diff <(echo a) <(echo b)"))))
  ;; diff + 两个 echo = 3 条调用
  (check (length calls) => 3)
  (check (field (car calls) 'command) => "diff")
  (check (field (car calls) 'dynamic-args?) => #t)
) ;let
;; 进程替换内部命令的可执行性同样会被分析（pipe 嵌套）
(let ((calls (sh-guard-walk (bash->sh-stem "diff <(echo a | tr a A) <(echo b)"))))
  (check (length calls) => 4)
  (check (field (car calls) 'command) => "diff")
) ;let
;; 非法 sh-proc-in 节点报错
(check-catch 'sh-guard-analysis-error
  (sh-guard-walk '(diff (sh-proc-in (echo) extra)))
) ;check-catch

;; case 语法：guard 需遍历各分支体中的命令（不因执行层不支持而漏检）
(check (length (sh-guard-walk (bash->sh-stem "case $x in a) echo A ;; *) echo other ;; esac"))
       ) ;length
  =>
  2
) ;check
;; case 分支内的危险命令仍能被 guard 分析
(check
  (field (car (sh-guard-walk (bash->sh-stem "case $x in a) rm -rf / ;; esac")))
    'command
  ) ;field
  =>
  "rm"
) ;check
;; 模式中的命令替换也被递归分析（模式词 + 分支体 echo = 2 条）
(check (length (sh-guard-walk (bash->sh-stem "case $(date) in a) echo A ;; esac")))
  =>
  2
) ;check
;; 非法 sh-case 节点报错
(check-catch 'sh-guard-analysis-error (sh-guard-walk '(sh-case)))
(check-catch 'sh-guard-analysis-error
  (sh-guard-walk '(sh-case "x" ("a" (echo "A"))))
) ;check-catch

(check-report)
