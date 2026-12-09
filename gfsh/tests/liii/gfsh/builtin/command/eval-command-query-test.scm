;; eval-command-query
;; command 内建查询模式（-v / -V）：复用 type 的分类与 PATH 查找，
;; -v 打印命令名或可执行文件路径，-V 打印 `name is ...` 详述。
;;
;; 语法
;; ----
;; (eval-command-query names mode p?)
;;
;; 参数
;; ----
;; names : list?
;; 已展开的命令名列表（字符串）。
;; mode  : symbol?
;; 'v 简述 / 'V 详述。
;; p?    : boolean?
;; 是否启用标准 PATH 兜底（-p）。
;;
;; 返回值
;; -----
;; integer?
;; 无命令名返回 0；多名字时只要有一个能找到即 0，全部找不到才 1
;; （对齐 bash 5.2 实测语义）。找不到的名字在 -v 下静默、在 -V 下向
;; stderr 报 `gfsh: command: <name>: not found`。

(import (scheme base)
  (scheme write)
  (liii check)
  (liii string)
  (liii gfsh builtin command)
) ;import

(check-set-mode! 'report-failed)

(define %no-such "gfsh_no_such_cmd_xyz")

;; 捕获 (退出码 . stdout)

(define (query-output names mode p?)
  (let ((code #f))
    (let ((out
            (with-output-to-string (lambda () (set! code (eval-command-query names mode p?)))
            ) ;with-output-to-string
          ) ;out
         ) ;
      (cons code out)
    ) ;let
  ) ;let
) ;define

;; 捕获 (退出码 . stderr)

(define (query-stderr names mode p?)
  (let ((saved *stderr*) (code #f))
    (dynamic-wind (lambda () (set! *stderr* (open-output-string)))
      (lambda ()
        (set! code (eval-command-query names mode p?))
        (cons code (get-output-string *stderr*))
      ) ;lambda
      (lambda () (set! *stderr* saved))
    ) ;dynamic-wind
  ) ;let
) ;define

;; 1. 无命令名：返回 0 且无输出（对齐 bash 的 `command -v`）
(check (query-output '() 'v #f) => (cons 0 ""))
(check (query-output '() 'V #f) => (cons 0 ""))

;; 2. -v：内建与关键字打印命令名本身
(check (query-output '("cd") 'v #f) => (cons 0 "cd\n"))
(check (query-output '("echo") 'v #f) => (cons 0 "echo\n"))
(check (query-output '("if") 'v #f) => (cons 0 "if\n"))
(check (query-output '("for") 'v #f) => (cons 0 "for\n"))
(check (query-output '("command") 'v #f) => (cons 0 "command\n"))
(check (query-output '("cd" "if") 'v #f) => (cons 0 "cd\nif\n"))

;; 3. -v：外部命令打印可执行文件路径
(let ((res (query-output '("ls") 'v #f)))
  (check (car res) => 0)
  (check (string-contains? (cdr res) "ls") => #t)
  (check (string-null? (cdr res)) => #f)
) ;let

;; 4. -v：找不到静默，返回 1
(check (query-output (list %no-such) 'v #f) => (cons 1 ""))
(check (query-stderr (list %no-such) 'v #f) => (cons 1 ""))

;; 5. -v 多名字：只要有一个能找到即 0，找不到的名字静默跳过
(check (query-output (list "cd" %no-such) 'v #f) => (cons 0 "cd\n"))
(check (query-output (list %no-such "cd") 'v #f) => (cons 0 "cd\n"))
(check (query-output (list %no-such "gfsh_no_such_cmd_xyz2") 'v #f)
  =>
  (cons 1 "")
) ;check

;; 6. -V：详述
(check (query-output '("cd") 'V #f) => (cons 0 "cd is a shell builtin\n"))
(check (query-output '("if") 'V #f) => (cons 0 "if is a shell keyword\n"))
(let ((res (query-output '("ls") 'V #f)))
  (check (car res) => 0)
  (check (string-starts? (cdr res) "ls is ") => #t)
) ;let

;; 7. -V：找不到向 stderr 报 not found，stdout 无输出，返回 1
(check (query-output (list %no-such) 'V #f) => (cons 1 ""))
(let ((res (query-stderr (list %no-such) 'V #f)))
  (check (car res) => 1)
  (check (string-contains? (cdr res)
           (string-append "gfsh: command: " %no-such ": not found")
         ) ;string-contains?
    =>
    #t
  ) ;check
) ;let

;; 8. 形如选项的命令名不得被 type 当成自己的选项（回归：`command -v ls -v`）
(check (query-output '("-v") 'v #f) => (cons 1 ""))
(check (query-stderr '("-v") 'v #f) => (cons 1 ""))
(let ((res (query-stderr '("-v") 'V #f)))
  (check (car res) => 1)
  (check (string-contains? (cdr res) "gfsh: command: -v: not found") => #t)
) ;let
(check (query-output '("--help") 'v #f) => (cons 1 ""))

;; 9. -p 兜底：不存在的命令在标准 PATH 中同样落空，返回 1
(check (query-output (list %no-such) 'v #t) => (cons 1 ""))
;; 内建命令不依赖 PATH，-p 不影响其输出
(check (query-output '("cd") 'v #t) => (cons 0 "cd\n"))

(check-report)
