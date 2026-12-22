;; sh-guard-walk-redirect-empty-invs
;; 验证被重定向命令不产生 invocation 时，重定向写目标仍被保留为一条 invocation。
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
;; 当被包裹命令本身不产生 invocation（如终止性 env 选项）时，重定向仍发生，
;; 应补一条携带 write-target 的 invocation，使策略能裁决该写；动态/不可定
;; 目标标为 'unknown-write-target。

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

(define (target-name inv)
  (path-name (path (field inv 'write-target)))
) ;define

(define (target-parent-name inv)
  (path-name (path-parent (path (field inv 'write-target))))
) ;define

;; env --version 打印后退出、不执行子命令：本身无 invocation；重定向到
;; out.txt 仍发生，应补一条携带该写目标的 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "env --version > out.txt") "/ws")))
  (check (length calls) => 1)
  (check (field (car calls) 'command) => #f)
  (check-true (string? (field (car calls) 'write-target)))
  (check (target-name (car calls)) => "out.txt")
  (check (target-parent-name (car calls)) => "ws")
) ;let

;; env --help 同样终止后退出，重定向写目标被保留。
(let ((calls (sh-guard-walk (bash->sh-stem "env --help > notes.txt") "/ws")))
  (check (length calls) => 1)
  (check (target-name (car calls)) => "notes.txt")
) ;let

;; 终止性选项后的子命令本不执行，整体无 invocation，重定向写目标仍被保留。
(let ((calls (sh-guard-walk (bash->sh-stem "env --version git status > out.txt") "/ws")
      ) ;calls
     ) ;
  (check (length calls) => 1)
  (check (target-name (car calls)) => "out.txt")
) ;let

;; 动态重定向目标 $OUT：不可定写目标标为 unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "env --version > $OUT") "/ws")))
  (check (length calls) => 1)
  (check (field (car calls) 'write-target) => 'unknown-write-target)
) ;let

;; 输入重定向 < 对无 invocation 命令：非写操作，不补 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "env --version < in.txt") "/ws")))
  (check (length calls) => 0)
) ;let

;; /dev/null 目标不算写操作：不补 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "env --version > /dev/null") "/ws")))
  (check (length calls) => 0)
) ;let

;; 对照：普通命令重定向仍按原行为各成一条 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "echo hi > out.txt") "/ws")))
  (check (length calls) => 1)
  (check (field (car calls) 'command) => "echo")
  (check (target-name (car calls)) => "out.txt")
) ;let

(check-report)
