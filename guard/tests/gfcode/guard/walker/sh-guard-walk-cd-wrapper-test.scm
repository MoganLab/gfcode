;; sh-guard-walk-cd-wrapper
;; command/builtin/env 包装器对 cd 跟踪的影响：command/builtin 运行真正的
;; shell 内置命令，其 cd 副作用外泄到当前 shell；env 在子进程环境中执行，
;; cd 不外泄。验证后续相对写目标按是否外泄解析。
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
;; 每项为 bash invocation 关联列表。command/builtin cd 后续相对写目标按新
;; cwd 解析（可定到工作区外）；env cd 后续相对写目标仍按原 cwd 解析。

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

;; command cd 外泄：后续 touch 按新 cwd 解析，落到 ws 的父目录下。
(let ((calls (sh-guard-walk (bash->sh-stem "command cd ..; touch a.txt") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => (path-name (path-parent (path "/ws"))))
  ) ;let
) ;let

;; builtin cd 外泄：与 command cd 同样按新 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "builtin cd ..; touch a.txt") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => (path-name (path-parent (path "/ws"))))
  ) ;let
) ;let

;; command cd 到子目录外泄：后续写目标按新 cwd 解析到子目录。
(let ((calls (sh-guard-walk (bash->sh-stem "command cd sub; touch a.txt") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => "sub")
  ) ;let
) ;let

;; builtin cd 到子目录外泄：同上。
(let ((calls (sh-guard-walk (bash->sh-stem "builtin cd sub; touch a.txt") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => "sub")
  ) ;let
) ;let

;; env cd 不外泄：env 在子进程环境运行外部 cd，不改变父 shell 目录，
;; 后续 touch 仍按原 cwd（/ws）解析。
(let ((calls (sh-guard-walk (bash->sh-stem "env cd sub; touch a.txt") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

;; command 包装的非 cd 命令仍正常分析（command echo）。
(let ((calls (sh-guard-walk (bash->sh-stem "command echo hi > out.txt") "/ws")))
  (let ((inv (find-by-command calls "echo")))
    (check (field inv 'command) => "echo")
    (check (target-name inv) => "out.txt")
  ) ;let
) ;let

;; builtin 包装的非 cd 命令仍正常分析。
(let ((calls (sh-guard-walk (bash->sh-stem "builtin echo hi > out.txt") "/ws")))
  (let ((inv (find-by-command calls "echo")))
    (check (field inv 'command) => "echo")
    (check (target-name inv) => "out.txt")
  ) ;let
) ;let

;; command cd 后命令本身仍被分析：echo 出现在调用列表中。
(let ((calls (sh-guard-walk (bash->sh-stem "command cd sub; echo hi") "/ws")))
  (check (field (find-by-command calls "echo") 'command) => "echo")
) ;let

(check-report)
