;; sh-guard-walk-sh-not
;; sh-not（!）只取反退出状态，内层命令在当前 shell 执行，cd/变量副作用
;; 外泄；sh-bg（&）后台子 shell 执行，cwd/变量不外泄。此前两者共享快照恢复，
;; 使 ! cd ..; touch a 丢失真实 cd 副作用，后续相对写按原 cwd 解析而放行。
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
;; ! 内层的 cd/变量副作用外泄到后续相对写目标；& 后台内层副作用不外泄。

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

;; ! cd 外泄：后续 touch 按新 cwd 解析到 ws 父目录。
(let ((calls (sh-guard-walk (bash->sh-stem "! cd ..; touch a.txt") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => (path-name (path-parent (path "/ws"))))
  ) ;let
) ;let

;; ! cd 到子目录外泄：后续写目标按新 cwd 解析到子目录。
(let ((calls (sh-guard-walk (bash->sh-stem "! cd sub; touch a.txt") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-parent-name inv) => "sub")
  ) ;let
) ;let

;; ! 变量赋值外泄：后续重定向按静态变量值解析到 ws 父目录外。
(let ((calls (sh-guard-walk (bash->sh-stem "! X=..; echo hi > $X/a.txt") "/ws")))
  (let ((inv (find-by-command calls "echo")))
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => (path-name (path-parent (path "/ws"))))
  ) ;let
) ;let

;; & 后台 cd 不外泄：后续 touch 仍按原 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "cd .. &; touch a.txt") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

;; & 后台变量赋值不外泄：后续重定向回退原态（X 未外泄 -> getenv/未知）。
(let ((calls (sh-guard-walk (bash->sh-stem "X=.. &; echo hi > $X/a.txt") "/ws")))
  (let ((inv (find-by-command calls "echo")))
    (check (field inv 'write-target) => 'unknown-write-target)
  ) ;let
) ;let

;; ! 内层非 cd/赋值命令仍被分析，且不改变 cwd。
(let ((calls (sh-guard-walk (bash->sh-stem "! echo hi > out.txt; touch a.txt") "/ws"))
     ) ;
  (let ((echo-inv (find-by-command calls "echo"))
        (touch-inv (find-by-command calls "touch"))
       ) ;
    (check (target-name echo-inv) => "out.txt")
    (check (target-parent-name touch-inv) => "ws")
  ) ;let
) ;let

(check-report)
