;; sh-guard-walk-env-cd
;; env 包装器在子进程环境执行外部程序，其 cd 不外泄到父 shell，故后续
;; 相对写目标仍按原 cwd 解析。验证 env cd 后的相对写目标不被新目录影响。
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
;; 每项为 bash invocation 关联列表。env cd 后续相对写目标按原 cwd 解析，
;; 不跟随 env 子进程的目录变更。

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

;; env cd 不外泄：env 在子进程环境运行外部 cd，不改变父 shell 目录，
;; 后续 touch 仍按原 cwd（/ws）解析。
(let ((calls (sh-guard-walk (bash->sh-stem "env cd sub; touch a.txt") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

;; env 带赋值前缀后 cd 仍不外泄。
(let ((calls (sh-guard-walk (bash->sh-stem "env FOO=bar cd sub; touch a.txt") "/ws"))
     ) ;
  (let ((inv (find-by-command calls "touch")))
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

;; env -i 后 cd 不外泄。
(let ((calls (sh-guard-walk (bash->sh-stem "env -i cd sub; touch a.txt") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

;; env cd 到工作区外不应让后续写目标落入越界：仍按原 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "env cd ..; touch a.txt") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

;; 对比：直接 cd 外泄，后续写目标按新 cwd 解析到子目录（基线对照）。
(let ((calls (sh-guard-walk (bash->sh-stem "cd sub; touch a.txt") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-parent-name inv) => "sub")
  ) ;let
) ;let

(check-report)
