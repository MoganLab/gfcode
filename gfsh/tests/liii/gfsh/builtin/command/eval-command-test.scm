;; eval-command
;; command 内建执行/查询入口：解析参数后按模式分派——查询（-v/-V）与
;; --help 在本进程求值并遵循重定向，执行模式经 dispatch 回调重新分派。
;;
;; 语法
;; ----
;; (eval-command args opts ev dispatch)
;;
;; 参数
;; ----
;; args    : list?
;; command 之后的原始参数列表（可含未展开的展开节点）。
;; opts    : list?
;; 重定向选项 plist（:stdout / :stdout-mode 等）。
;; ev      : procedure?
;; 公开 sh-stem-eval，用于展开参数时的命令替换（查询/help 路径未使用）。
;; dispatch : procedure?
;; (head-name rest opts std) -> exit-code，执行模式分派回调；std 为 -p
;; 兜底命中的绝对路径或 #f。
;;
;; 返回值
;; -----
;; integer?
;; 无效选项返回 2；无命令名返回 0；查询/执行模式返回对应退出码；
;; --help 返回 0（帮助写 stdout）。

(import (scheme base)
  (scheme write)
  (liii check)
  (liii string)
  (liii gfsh builtin command)
) ;import

(check-set-mode! 'report-failed)

(define %no-such "gfsh_no_such_cmd_xyz")

;; 捕获 (退出码 . stdout)，opts 为 '()、ev 用查询路径不需要的 #f

(define (run args)
  (let ((code #f))
    (let ((out
            (with-output-to-string
              (lambda () (set! code (eval-command args '() #f (lambda args 0))))
            ) ;with-output-to-string
          ) ;out
         ) ;
      (cons code out)
    ) ;let
  ) ;let
) ;define

;; 捕获 (退出码 . stderr)

(define (run-stderr args)
  (let ((saved *stderr*) (code #f))
    (dynamic-wind (lambda () (set! *stderr* (open-output-string)))
      (lambda ()
        (set! code (eval-command args '() #f (lambda args 0)))
        (cons code (get-output-string *stderr*))
      ) ;lambda
      (lambda () (set! *stderr* saved))
    ) ;dynamic-wind
  ) ;let
) ;define

;; 执行模式：记录 dispatch 收到的 (head-name rest opts std)，
;; 返回固定退出码 7 以便断言 eval-command 的返回值。

(define %dispatch-calls '())

(define (recording-dispatch head-name rest opts std)
  (set! %dispatch-calls (cons (list head-name rest opts std) %dispatch-calls))
  7
) ;define

(define (run-exec args)
  (set! %dispatch-calls '())
  (let ((code (eval-command args '() #f recording-dispatch)))
    (cons code %dispatch-calls)
  ) ;let
) ;define

;; 1. 无命令名：返回 0 且无输出
(check (run '()) => (cons 0 ""))
(check (run '("--")) => (cons 0 ""))

;; 2. 无效选项：stderr 报 invalid option + 用法行，退出码 2
(check (run '("-z" "ls")) => (cons 2 ""))
(let ((res (run-stderr '("-z" "ls"))))
  (check (car res) => 2)
  (check (string-contains? (cdr res) "gfsh: command: -z: invalid option") => #t)
  (check (string-contains? (cdr res) "command: usage: command [-pVv]") => #t)
) ;let

;; 3. --help：帮助写 stdout，退出码 0
(let ((res (run '("--help"))))
  (check (car res) => 0)
  (check (string-starts? (cdr res) "command: command [-pVv] command [arg ...]")
    =>
    #t
  ) ;check
) ;let

;; 4. 查询模式 -v：委托 eval-command-query，打印命令名
(check (run '("-v" "cd")) => (cons 0 "cd\n"))
(check (run '("-v" "if")) => (cons 0 "if\n"))
(check (run '("-v" "cd" "if")) => (cons 0 "cd\nif\n"))

;; 5. 查询模式 -V：详述
(check (run '("-V" "cd")) => (cons 0 "cd is a shell builtin\n"))
(check (run '("-V" "if")) => (cons 0 "if is a shell keyword\n"))

;; 6. 查询模式找不到：-v 静默返回 1，-V 向 stderr 报 not found
(check (run (list "-v" %no-such)) => (cons 1 ""))
(check (run-stderr (list "-v" %no-such)) => (cons 1 ""))
(let ((res (run-stderr (list "-V" %no-such))))
  (check (car res) => 1)
  (check (string-contains? (cdr res)
           (string-append "gfsh: command: " %no-such ": not found")
         ) ;string-contains?
    =>
    #t
  ) ;check
) ;let

;; 7. 执行模式：剥掉前缀后经 dispatch 回调，传入命令名与剩余参数；
;;    std 为 #f（未用 -p 或当前 PATH 命中），返回 dispatch 的退出码。
(let ((res (run-exec '("echo" "hi"))))
  (check (car res) => 7)
  ;; 记录 (head-name rest opts std)
  (check (cadr res) => (list "echo" '("hi") '() #f))
) ;let

;; 8. 执行模式内建命令：command cd 经 dispatch 回调（内建仍在当前 shell 生效）
(let ((res (run-exec '("cd" "tests"))))
  (check (car res) => 7)
  (check (cadr res) => (list "cd" '("tests") '() #f))
) ;let

;; 9. 执行模式 -- 结束选项：之后首个词为命令名
(let ((res (run-exec '("--" "echo" "hi"))))
  (check (car res) => 7)
  (check (cadr res) => (list "echo" '("hi") '() #f))
) ;let

;; 10. 选项只在第一个命令名之前识别：echo 的 -n 属于内层
(let ((res (run-exec '("echo" "-n" "x"))))
  (check (car res) => 7)
  (check (cadr res) => (list "echo" '("-n" "x") '() #f))
) ;let

(check-report)
