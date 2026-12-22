;; touch-permissions
;; 根据解析结果产生写权限请求。touch 对每个操作数修改时间戳或创建空文件，
;; 因此每个操作数都是写目标。
;;
;; 语法
;; ----
;; (touch-permissions parsed)
;;
;; 参数
;; ----
;; parsed : list?
;; parse-touch 返回的关联列表。
;;
;; 返回值
;; ----
;; list?
;; 每个操作数一条 write 权限；默认形式 entry?=#f（跟随最终符号链接），
;; -h/--no-dereference 时 entry?=#t（不跟随最终符号链接）。动态操作数
;; 标记为 unknown-write-target；单独 - 表示标准输出关联文件，也标记为
;; unknown-write-target；无操作数时标记 unknown-write-target。
;; --help/--version 不产生写权限。

(import (scheme base)
  (liii check)
  (gfcode guard types)
  (gfcode guard command touch)
) ;import
(check-set-mode! 'report-failed)

(define (perm-path p)
  (sh-guard-permission-path p)
) ;define

(define (perm-kind p)
  (sh-guard-permission-kind p)
) ;define

(define (perm-entry? p)
  (sh-guard-permission-entry? p)
) ;define

;; 单个操作数：一条权限。
(check
  (map perm-path (touch-permissions (parse-touch '("a.txt"))))
  =>
  '("a.txt")
) ;check

;; 多个操作数：每条权限，自然顺序。
(check
  (map perm-path (touch-permissions (parse-touch '("a" "b" "c"))))
  =>
  '("a" "b" "c")
) ;check

;; 选项被跳过，操作数仍计入。
(check
  (map perm-path (touch-permissions (parse-touch '("-a" "-c" "f.txt"))))
  =>
  '("f.txt")
) ;check

;; -d 取值被跳过，不产生写权限。
(check
  (map perm-path (touch-permissions (parse-touch '("-d" "yesterday" "a"))))
  =>
  '("a")
) ;check

;; -r 参考文件被跳过，不产生写权限。
(check
  (map perm-path (touch-permissions (parse-touch '("-r" "ref" "a"))))
  =>
  '("a")
) ;check

;; 工作区外路径照旧计入（裁决由 policy 完成）。
(check
  (map perm-path (touch-permissions (parse-touch '("../outside"))))
  =>
  '("../outside")
) ;check

;; 动态操作数：标记 unknown-write-target，静态操作数照旧。
(check
  (map perm-path (touch-permissions (parse-touch '(#f "a"))))
  =>
  '(unknown-write-target "a")
) ;check

(check
  (map perm-path (touch-permissions (parse-touch '("a" #f))))
  =>
  '("a" unknown-write-target)
) ;check

;; 无操作数：标记 unknown-write-target（fail-closed）。
(check (map perm-path (touch-permissions (parse-touch '())))
  =>
  '(unknown-write-target)
) ;check

;; 仅选项、无操作数：标记 unknown-write-target。
(check
  (map perm-path (touch-permissions (parse-touch '("-ac"))))
  =>
  '(unknown-write-target)
) ;check

;; 默认形式 entry?=#f：跟随最终符号链接。
(check
  (every (lambda (p) (eq? (perm-entry? p) #f))
    (touch-permissions (parse-touch '("a" "b")))
  ) ;every
  =>
  #t
) ;check

;; -h 形式 entry?=#t：不跟随最终符号链接。
(check
  (every (lambda (p) (eq? (perm-entry? p) #t))
    (touch-permissions (parse-touch '("-h" "a" "b")))
  ) ;every
  =>
  #t
) ;check

;; --no-dereference 长形式同样 entry?=#t。
(check
  (perm-entry?
    (car (touch-permissions (parse-touch '("--no-dereference" "a"))))
  ) ;perm-entry?
  =>
  #t
) ;check

;; 每条权限记录的 kind 均为 write。
(check
  (every (lambda (p) (eq? (perm-kind p) 'write))
    (touch-permissions (parse-touch '("a" "b" "c")))
  ) ;every
  =>
  #t
) ;check

;; 多操作数产生对应条数的权限。
(check
  (length (touch-permissions (parse-touch '("a" "b" "c"))))
  =>
  3
) ;check

;; --help 不产生写权限。
(check (touch-permissions (parse-touch '("--help"))) => '())

;; --version 不产生写权限。
(check (touch-permissions (parse-touch '("--version"))) => '())

;; 单独 - 表示标准输出关联文件，标为 unknown-write-target（fail-closed）。
(check
  (map perm-path (touch-permissions (parse-touch '("-"))))
  =>
  '(unknown-write-target)
) ;check

;; touch - a：- 标为 unknown-write-target，其余静态操作数照旧。
(check
  (map perm-path (touch-permissions (parse-touch '("-" "a"))))
  =>
  '(unknown-write-target "a")
) ;check

(check-report)
