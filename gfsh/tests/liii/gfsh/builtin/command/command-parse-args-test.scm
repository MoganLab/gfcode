;; command-parse-args
;; 解析 command 内建的参数：识别 [-pVv] 合并短选项、`--` 与 `--help`。
;; 纯函数：不展开参数、不产生任何输出，错误与帮助文本以返回值交调用方输出。
;;
;; 语法
;; ----
;; (command-parse-args args)
;;
;; 参数
;; ----
;; args : list?
;; command 之后的原始参数列表，可含未展开的展开节点（非字符串一律按命令名/参数处理）。
;;
;; 返回值
;; -----
;; (values status mode p? names message)
;; status  : integer?  0 表示正常，2 表示无效选项
;; mode    : symbol?   'exec 执行 / 'v 简述 / 'V 详述 / 'help 打印帮助
;; p?      : boolean?  是否启用标准 PATH 兜底（-p）
;; names   : list?     选项之后的命令名与参数（原样保留、顺序不变）
;; message : string?   需调用方输出的文本：无效选项为 stderr 报错，'help 为 stdout
;;                     帮助；无需输出时为 #f

(import (scheme base)
  (scheme write)
  (liii check)
  (liii string)
  (liii gfsh builtin command)
) ;import

(check-set-mode! 'report-failed)

;; 便于整体断言多返回值

(define (parse->list args)
  (let-values (((status mode p? names message) (command-parse-args args)))
    (list status mode p? names message)
  ) ;let-values
) ;define

;; 1. 空参数与纯选项：无命令名，mode 为 'exec，退出码由调用方给 0
(check (parse->list '()) => (list 0 'exec #f '() #f))
(check (parse->list '("-p")) => (list 0 'exec #t '() #f))
(check (parse->list '("-v")) => (list 0 'v #f '() #f))
(check (parse->list '("-V")) => (list 0 'V #f '() #f))
(check (parse->list '("--")) => (list 0 'exec #f '() #f))

;; 2. 单个选项与合并短选项
(check (parse->list '("-v" "ls")) => (list 0 'v #f '("ls") #f))
(check (parse->list '("-V" "ls")) => (list 0 'V #f '("ls") #f))
(check (parse->list '("-p" "ls")) => (list 0 'exec #t '("ls") #f))
(check (parse->list '("-pv" "ls")) => (list 0 'v #t '("ls") #f))
(check (parse->list '("-Vp" "ls")) => (list 0 'V #t '("ls") #f))
(check (parse->list '("-vp" "ls")) => (list 0 'v #t '("ls") #f))
;; 同一选项重复出现时以最后一次为准
(check (parse->list '("-vV" "ls")) => (list 0 'V #f '("ls") #f))
(check (parse->list '("-Vv" "ls")) => (list 0 'v #f '("ls") #f))
;; 选项可分多个参数给出
(check (parse->list '("-p" "-v" "ls")) => (list 0 'v #t '("ls") #f))

;; 3. 选项只在第一个命令名之前识别：命令名之后的 -v 属于内层命令
(check (parse->list '("ls" "-v")) => (list 0 'exec #f '("ls" "-v") #f))
(check (parse->list '("ls" "-p" "-V"))
  =>
  (list 0 'exec #f '("ls" "-p" "-V") #f)
) ;check
(check (parse->list '("-v" "ls" "-v")) => (list 0 'v #f '("ls" "-v") #f))

;; 4. `--` 结束选项解析，其后全部是命令名/参数
(check (parse->list '("--" "-v")) => (list 0 'exec #f '("-v") #f))
(check (parse->list '("-v" "--" "ls")) => (list 0 'v #f '("ls") #f))
(check (parse->list '("--" "--help")) => (list 0 'exec #f '("--help") #f))
;; 命令名之后出现的 `--` 不再是选项终止符
(check (parse->list '("ls" "--")) => (list 0 'exec #f '("ls" "--") #f))

;; 5. 单个 `-` 与空串按命令名处理（长度不足 2 的不算选项）
(check (parse->list '("-")) => (list 0 'exec #f '("-") #f))
(check (parse->list '("")) => (list 0 'exec #f '("") #f))

;; 6. 非字符串参数（未展开节点）按命令名/参数原样保留
(check
  (parse->list (list "-v" '(sh-cmd (echo "ls"))))
  =>
  (list 0 'v #f (list '(sh-cmd (echo "ls"))) #f)
) ;check

;; 7. --help：mode 为 'help，message 为帮助文本，不产出命令名
(let-values (((status mode p? names message) (command-parse-args '("--help"))))
  (check status => 0)
  (check mode => 'help)
  (check p? => #f)
  (check names => '())
  (check (string-starts? message "command: command [-pVv] command [arg ...]")
    =>
    #t
  ) ;check
  (check (string-contains? message "-p") => #t)
  (check (string-contains? message "Exit Status") => #t)
) ;let-values
;; 命令名之后的 --help 属于内层命令
(check (parse->list '("ls" "--help")) => (list 0 'exec #f '("ls" "--help") #f))

;; 8. 无效选项：status 2，message 含 invalid option 与用法行，names 为空
(let-values (((status mode p? names message) (command-parse-args '("-z" "ls"))))
  (check status => 2)
  (check names => '())
  (check (string-contains? message "gfsh: command: -z: invalid option") => #t)
  (check (string-contains? message "command: usage: command [-pVv] command [arg ...]")
    =>
    #t
  ) ;check
) ;let-values
;; 合并选项里首个非法字符决定报错内容
(let-values (((status mode p? names message) (command-parse-args '("-az"))))
  (check status => 2)
  (check (string-contains? message "gfsh: command: -a: invalid option") => #t)
) ;let-values

;; 9. 纯函数：解析过程不向 stdout 写任何内容（帮助与报错都只经 message 返回）
(check
  (with-output-to-string (lambda () (command-parse-args '("--help"))))
  =>
  ""
) ;check
(check
  (with-output-to-string (lambda () (command-parse-args '("-z"))))
  =>
  ""
) ;check

(check-report)
