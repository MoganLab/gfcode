;; eval-type
;; 内建 type：显示命令的类型与执行路径信息。
;;
;; 语法
;; ----
;; (eval-type args)
;;
;; 参数
;; ----
;; args : list?
;; 已展开的字符串参数列表，支持 [-afptP] 选项及待查询的命令名。
;;
;; 返回值
;; -----
;; integer?
;; 成功时返回 0；若存在未找到的命令或参数非字符串返回 1；若包含无效选项返回 2。

(import (scheme base)
  (scheme write)
  (liii check)
  (liii string)
  (liii gfsh builtin type)
) ;import

(check-set-mode! 'report-failed)

;; 1. 无参数及空选项
(check (eval-type '()) => 0)
(check (eval-type '("--")) => 0)
(check (eval-type '("-a")) => 0)
(check (eval-type '("-t")) => 0)
(check (eval-type '("-p")) => 0)
(check (eval-type '("-P")) => 0)

;; 2. 内建与关键字查询
(check (eval-type '("cd")) => 0)
(check
  (with-output-to-string (lambda () (eval-type '("cd"))))
  =>
  "cd is a shell builtin\n"
) ;check
(check
  (with-output-to-string (lambda () (eval-type '("echo"))))
  =>
  "echo is a shell builtin\n"
) ;check
(check
  (with-output-to-string (lambda () (eval-type '("type"))))
  =>
  "type is a shell builtin\n"
) ;check
(check
  (with-output-to-string (lambda () (eval-type '("command"))))
  =>
  "command is a shell builtin\n"
) ;check
(check
  (with-output-to-string (lambda () (eval-type '("if"))))
  =>
  "if is a shell keyword\n"
) ;check
(check
  (with-output-to-string (lambda () (eval-type '("for"))))
  =>
  "for is a shell keyword\n"
) ;check
(check
  (with-output-to-string (lambda () (eval-type '("while"))))
  =>
  "while is a shell keyword\n"
) ;check

;; 3. 外部命令查询
(check (eval-type '("ls")) => 0)
(check
  (string-starts?
    (with-output-to-string (lambda () (eval-type '("ls"))))
    "ls is "
  ) ;string-starts?
  =>
  #t
) ;check

;; 4. 未找到命令（输出至 stderr，stdout 为空，退出码为 1）
(check
  (with-output-to-string (lambda () (eval-type '("gfsh_no_such_cmd_xyz"))))
  =>
  ""
) ;check
(check (eval-type '("gfsh_no_such_cmd_xyz")) => 1)
;; 多个命令中包含未找到命令时退出码为 1
(check (eval-type '("cd" "gfsh_no_such_cmd_xyz")) => 1)

;; 5. -t 选项（仅输出类型：builtin, keyword, file；找不到静默且退出码 1）
(check
  (with-output-to-string (lambda () (eval-type '("-t" "cd"))))
  =>
  "builtin\n"
) ;check
(check
  (with-output-to-string (lambda () (eval-type '("-t" "for"))))
  =>
  "keyword\n"
) ;check
(check
  (with-output-to-string (lambda () (eval-type '("-t" "ls"))))
  =>
  "file\n"
) ;check
(check
  (with-output-to-string (lambda () (eval-type '("-t" "gfsh_no_such_cmd_xyz"))))
  =>
  ""
) ;check
(check (eval-type '("-t" "gfsh_no_such_cmd_xyz")) => 1)

;; 6. -p 选项（仅文件打印路径，内建/关键字不打印但成功，找不到退出码 1）
(check
  (with-output-to-string (lambda () (eval-type '("-p" "cd"))))
  =>
  ""
) ;check
(check (eval-type '("-p" "cd")) => 0)
(check
  (not
    (string-null?
      (with-output-to-string (lambda () (eval-type '("-p" "ls"))))
    ) ;string-null?
  ) ;not
  =>
  #t
) ;check
(check (eval-type '("-p" "ls")) => 0)
(check (eval-type '("-p" "gfsh_no_such_cmd_xyz")) => 1)

;; 7. -P 选项（强制在 PATH 中搜索，内建若无外部文件则失败）
(check (eval-type '("-P" "cd")) => 1)
(check
  (with-output-to-string (lambda () (eval-type '("-P" "cd"))))
  =>
  ""
) ;check
(check (eval-type '("-P" "ls")) => 0)
(check
  (not
    (string-null?
      (with-output-to-string (lambda () (eval-type '("-P" "ls"))))
    ) ;string-null?
  ) ;not
  =>
  #t
) ;check

;; 8. -a 选项（显示全部位置）及组合选项
(check
  (with-output-to-string (lambda () (eval-type '("-a" "cd"))))
  =>
  "cd is a shell builtin\n"
) ;check
(check
  (string-contains?
    (with-output-to-string (lambda () (eval-type '("-a" "echo"))))
    "echo is a shell builtin"
  ) ;string-contains?
  =>
  #t
) ;check
(check
  (with-output-to-string (lambda () (eval-type '("-at" "cd"))))
  =>
  "builtin\n"
) ;check
(check
  (with-output-to-string (lambda () (eval-type '("-ap" "cd"))))
  =>
  ""
) ;check
(check (eval-type '("-ap" "cd")) => 0)

;; 9. 选项覆盖与终止
(check
  (with-output-to-string (lambda () (eval-type '("-pt" "cd"))))
  =>
  "builtin\n"
) ;check
(check
  (with-output-to-string (lambda () (eval-type '("-tp" "cd"))))
  =>
  ""
) ;check
(check (eval-type '("--" "-p")) => 1)

;; 9.5 --help 选项（bash 约定：打印长帮助到 stdout 并返回 0）
(check (eval-type '("--help")) => 0)
(check
  (string-starts?
    (with-output-to-string (lambda () (eval-type '("--help"))))
    "type: type [-afptP] name [name ...]"
  ) ;string-starts?
  =>
  #t
) ;check
(check
  (string-contains?
    (with-output-to-string (lambda () (eval-type '("--help"))))
    "Display information about command type."
  ) ;string-contains?
  =>
  #t
) ;check
;; --help 优先于其它参数：即便其后有命令名也只打印帮助并成功退出
(check (eval-type '("--help" "cd")) => 0)
(check
  (string-contains?
    (with-output-to-string (lambda () (eval-type '("--help" "cd"))))
    "type [-afptP]"
  ) ;string-contains?
  =>
  #t
) ;check

;; 10. 无效选项与参数错误
(check (eval-type '("-z")) => 2)
(check (eval-type '("-az")) => 2)
(check (eval-type '(123)) => 1)

;; 11. 带目录路径的命令
(check (eval-type '("/bin/ls")) => 0)
(check
  (with-output-to-string (lambda () (eval-type '("/bin/ls"))))
  =>
  "/bin/ls is /bin/ls\n"
) ;check
(check (eval-type '("/no/such/path/xyz")) => 1)
(check (eval-type '("/tmp")) => 1)

(check-report)
