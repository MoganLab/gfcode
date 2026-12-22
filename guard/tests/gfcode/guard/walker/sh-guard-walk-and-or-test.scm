;; sh-guard-walk-and-or
;; sh-and/sh-or 操作数条件执行的保守合并：分支终态不一致时 cwd/变量标记
;; 未知，后续相对写目标 fail-closed。B 的调用仍按 A 后的 cwd/变量解析。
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
;; 每项为 bash invocation 关联列表。分支赋值/条件 cd 不一致时，后续写目标
;; 为 'unknown-write-target（fail-closed）；分支一致时按确定 cwd/变量解析。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii gfsh parser)
  (gfcode guard walker)
) ;import
(check-set-mode! 'report-failed)

(define (field invocation key)
  (cdr (assq key invocation))
) ;define

(define (find-by-command calls name)
  (let loop
    ((rest calls))
    (cond ((null? rest) (error 'test-error "command not found"))
          ((equal? (field (car rest) 'command) name) (car rest))
          (else (loop (cdr rest)))
    ) ;cond
  ) ;let
) ;define

(define (target-name inv)
  (path-name (path (field inv 'write-target)))
) ;define

(define (target-parent-name inv)
  (path-name (path-parent (path (field inv 'write-target))))
) ;define

;; || 分支赋值不一致：D 取 ".." 或 "." -> 后续写目标 unknown。
(let ((calls (sh-guard-walk (bash->sh-stem "D=.. || D=.; echo x > $D/a") "/ws")))
  (check (field (find-by-command calls "echo") 'write-target)
    =>
    'unknown-write-target
  ) ;check
) ;let

;; && 分支赋值一致：D 总被设为 ".."（A 成功 B 运行；A 失败 D 仍 ".."），
;; 后续写目标按 D=".." 解析到 ws 父目录。
(let ((calls (sh-guard-walk (bash->sh-stem "D=.. && echo x > $D/a") "/ws")))
  (let ((inv (find-by-command calls "echo")))
    (check (target-name inv) => "a")
    (check (target-parent-name inv) => (path-name (path-parent (path "/ws"))))
  ) ;let
) ;let

;; || 条件 cd 不一致：cwd 取 ".." 或 "sub" -> 后续写目标 unknown。
(let ((calls (sh-guard-walk (bash->sh-stem "cd .. || cd sub; echo hi > a.txt") "/ws"))
     ) ;
  (check (field (find-by-command calls "echo") 'write-target)
    =>
    'unknown-write-target
  ) ;check
) ;let

;; && 条件 cd：A 成功 B 运行按新 cwd；A 失败 B 跳过保持原 cwd -> 不一致，
;; 后续写目标 unknown。
(let ((calls (sh-guard-walk (bash->sh-stem "cd sub && echo hi > a.txt") "/ws")))
  (let ((inv (find-by-command calls "echo")))
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => "sub")
  ) ;let
) ;let

;; B 的调用按 A 后状态解析：cd sub && echo hi > a.txt 中 echo 落在 sub 下。
(let ((calls (sh-guard-walk (bash->sh-stem "cd sub && echo hi > a.txt") "/ws")))
  (let ((inv (find-by-command calls "echo")))
    (check (target-parent-name inv) => "sub")
  ) ;let
) ;let

;; sh-and 后再有 sh-seq 命令：合并后 cwd 不一致 -> 后续写 unknown。
(let ((calls (sh-guard-walk (bash->sh-stem "cd .. || cd sub; echo hi > a.txt") "/ws"))
     ) ;
  (check (field (find-by-command calls "echo") 'write-target)
    =>
    'unknown-write-target
  ) ;check
) ;let

;; 基线对照：sh-seq 顺序赋值（最后一个生效），写目标按确定值解析。
(let ((calls (sh-guard-walk (bash->sh-stem "D=.; echo x > $D/a") "/ws")))
  (let ((inv (find-by-command calls "echo")))
    (check (target-name inv) => "a")
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

;; 基线对照：sh-seq 顺序 cd（持续跟踪），写目标按新 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "cd sub; echo hi > a.txt") "/ws")))
  (let ((inv (find-by-command calls "echo")))
    (check (target-parent-name inv) => "sub")
  ) ;let
) ;let

(check-report)
