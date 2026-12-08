;; command 内建命令
;; 验证 sh-stem-eval 对 command 节点的分派：执行模式剥掉前缀后重新分派
;; （内建命令仍在当前 shell 生效）、-v/-V 查询、`--`/`--help`/无效选项，
;; 以及命令替换、管道与后台成员；`command rm` 不得绕过安全沙箱。
;;
;; 语法
;; ----
;; (sh-stem-eval '(command ...))
;;
;; 参数
;; ----
;; stem : pair?
;; 以 command 为命令头的 sh-stem 节点，可嵌在组合子、重定向、管道与命令替换中。
;;
;; 返回值
;; -----
;; integer?
;; 执行模式返回内层命令退出码（找不到为 127）；无命令名返回 0；无效选项返回 2；
;; 查询模式多名字时只要有一个能找到即 0，全部找不到才 1；命中 rm 黑名单时抛
;; security-error。

(import (scheme base)
  (scheme file)
  (scheme read)
  (liii check)
  (liii os)
  (liii string)
  (liii gfsh eval)
) ;import

(check-set-mode! 'report-failed)

(define %no-such "gfsh_no_such_cmd_xyz")

;; 捕获 (退出码 . stdout)

(define (run-stem stem)
  (let ((code #f))
    (let ((out (with-output-to-string (lambda () (set! code (sh-stem-eval stem))))))
      (cons code out)
    ) ;let
  ) ;let
) ;define

;; 捕获 (退出码 . stderr)

(define (run-stem-stderr stem)
  (let ((saved *stderr*) (code #f))
    (dynamic-wind (lambda () (set! *stderr* (open-output-string)))
      (lambda ()
        (set! code (sh-stem-eval stem))
        (cons code (get-output-string *stderr*))
      ) ;lambda
      (lambda () (set! *stderr* saved))
    ) ;dynamic-wind
  ) ;let
) ;define

;; 派生 gf sh 依赖项目根的 gfproject.json 工具注册（同 sh-pipe-group-test.scm）：
;; gf test 的 cwd 是 domain 根，先切到项目根再执行，结束后恢复。

(define (find-project-root)
  (let loop
    ((dirs '("." ".." "../.." "../../..")))
    (cond ((null? dirs) #f)
          ((file-exists? (string-append (car dirs) "/gfproject.json")) (car dirs))
          (else (loop (cdr dirs)))
    ) ;cond
  ) ;let
) ;define

;; 1. 无命令名：成功且无输出（对齐 bash 的 `command` / `command -v`）
(check (run-stem '(command)) => (cons 0 ""))
(check (run-stem '(command "--")) => (cons 0 ""))
(check (run-stem '(command "-v")) => (cons 0 ""))
(check (run-stem '(command "-p")) => (cons 0 ""))

;; 2. 查询模式 -v / -V
(check (run-stem '(command "-v" "cd")) => (cons 0 "cd\n"))
(check (run-stem '(command "-V" "cd")) => (cons 0 "cd is a shell builtin\n"))
(check (run-stem '(command "-v" "if")) => (cons 0 "if\n"))
(check (run-stem '(command "-V" "if")) => (cons 0 "if is a shell keyword\n"))
(check (run-stem '(command "-v" "command")) => (cons 0 "command\n"))
;; 外部命令打印路径
(let ((res (run-stem '(command "-v" "ls"))))
  (check (car res) => 0)
  (check (string-contains? (cdr res) "ls") => #t)
) ;let
;; 找不到：-v 静默返回 1；-V 向 stderr 报 not found
(check (run-stem (list 'command "-v" %no-such)) => (cons 1 ""))
(check (run-stem (list 'command "-V" %no-such)) => (cons 1 ""))
(let ((res (run-stem-stderr (list 'command "-V" %no-such))))
  (check (car res) => 1)
  (check (string-contains? (cdr res)
           (string-append "gfsh: command: " %no-such ": not found")
         ) ;string-contains?
    =>
    #t
  ) ;check
) ;let
;; 多名字：只要有一个能找到即 0
(check (run-stem (list 'command "-v" "cd" %no-such)) => (cons 0 "cd\n"))

;; 3. 执行模式：内建与外部命令都按内层命令分派，退出码透传
(check (run-stem '(command "echo" "hi")) => (cons 0 "hi\n"))
(check (run-stem '(command "true")) => (cons 0 ""))
(check (run-stem '(command "false")) => (cons 1 ""))
;; 选项只在第一个命令名之前识别：-n 属于内层 echo
(check (run-stem '(command "echo" "-n" "x")) => (cons 0 "x"))
;; `--` 结束选项解析
(check (run-stem '(command "--" "echo" "hi")) => (cons 0 "hi\n"))
;; 找不到：127 + command not found（对齐 bash）
(check (run-stem (list 'command %no-such)) => (cons 127 ""))
(let ((res (run-stem-stderr (list 'command %no-such))))
  (check (car res) => 127)
  (check (string-contains? (cdr res)
           (string-append "gfsh: " %no-such ": command not found")
         ) ;string-contains?
    =>
    #t
  ) ;check
) ;let

;; 4. 无效选项：stderr 报 invalid option + 用法行，退出码 2
(check (run-stem '(command "-z" "ls")) => (cons 2 ""))
(let ((res (run-stem-stderr '(command "-z" "ls"))))
  (check (car res) => 2)
  (check (string-contains? (cdr res) "gfsh: command: -z: invalid option") => #t)
  (check (string-contains? (cdr res) "command: usage: command [-pVv]") => #t)
) ;let

;; 5. --help：帮助写 stdout，退出码 0
(let ((res (run-stem '(command "--help"))))
  (check (car res) => 0)
  (check (string-starts? (cdr res) "command: command [-pVv] command [arg ...]")
    =>
    #t
  ) ;check
) ;let

;; 6. 内建命令仍在当前 shell 生效：command cd 的 cwd 变更不外泄到子进程
(let ((orig (getcwd)))
  (dynamic-wind (lambda () #f)
    (lambda ()
      (check (sh-stem-eval '(command "cd" "tests")) => 0)
      (check (string-contains? (getcwd) "tests") => #t)
    ) ;lambda
    (lambda () (chdir orig))
  ) ;dynamic-wind
) ;let

;; 7. 命令替换：查询模式与执行模式都能被捕获
(check
  (run-stem '(echo (sh-cmd (command "-v" "cd"))))
  =>
  (cons 0 "cd\n")
) ;check
(check
  (run-stem '(echo (sh-cmd (command "echo" "nested"))))
  =>
  (cons 0 "nested\n")
) ;check

;; 8. 重定向：查询输出写文件
(check (run-stem '(sh-out "gfsh_command_builtin.txt" (command "-v" "cd")))
  =>
  (cons 0 "")
) ;check
(when (file-exists? "gfsh_command_builtin.txt")
  (call-with-input-file "gfsh_command_builtin.txt"
    (lambda (p) (check (read-line p) => "cd"))
  ) ;call-with-input-file
  (delete-file "gfsh_command_builtin.txt")
) ;when

;; 9. type 集成：command 登记为内建
(check (run-stem '(type "command")) => (cons 0 "command is a shell builtin\n"))

;; 10. 安全沙箱：command 前缀不得绕过 rm 黑名单（查询模式不执行命令，不拦截）
(check-catch 'security-error (sh-stem-eval '(command "rm" "-rf" "x")))
(check-catch 'security-error (sh-stem-eval '(command "-p" "rm")))
(check-catch 'security-error (sh-stem-eval '(command "command" "rm")))
(check-catch 'security-error
  (sh-stem-eval '(echo (sh-cmd (command "rm" "-rf" "x"))))
) ;check-catch
(check (integer? (sh-stem-eval '(command "-v" "rm"))) => #t)

;; 11. 管道与后台成员：整节点交给 gf sh 子进程求值
;; 管道成员经 gf sh 子进程输出，Windows 下换行为 \r\n，统一归一化后再断言。
(let ((orig-dir (getcwd)) (root (find-project-root)))
  (when root
    (dynamic-wind (lambda () (chdir root))
      (lambda ()
        (let ((res (run-stem '(sh-pipe (command "-v" "cd") (command "-v" "if")))))
          (check (car res) => 0)
          (check (string-replace (cdr res) "\r\n" "\n") => "if\n")
        ) ;let
        (let ((res (run-stem '(sh-pipe (command "echo" "hi")
                                (command "-v" "cd")))))
          (check (car res) => 0)
          (check (string-replace (cdr res) "\r\n" "\n") => "cd\n")
        ) ;let
        ;; 手写 stem 的裸符号 command 等价于 (command)，不得被当成外部命令派生
        (let ((res (run-stem '(sh-pipe command (command "-v" "if")))))
          (check (car res) => 0)
          (check (string-replace (cdr res) "\r\n" "\n") => "if\n")
        ) ;let
        (check (sh-stem-eval '(sh-bg (command "-v" "cd"))) => 0)
      ) ;lambda
      (lambda () (chdir orig-dir))
    ) ;dynamic-wind
  ) ;when
) ;let

(check-report)
