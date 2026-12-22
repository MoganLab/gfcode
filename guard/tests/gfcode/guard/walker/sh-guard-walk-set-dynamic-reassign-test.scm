;; sh-guard-walk-set-dynamic-reassign
;; 验证动态重赋值会覆盖此前的静态值：变量被赋为不可静态确定的内容后，
;; 后续引用应取 #f（resolve 为 unknown-write-target），而非残留旧静态值。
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
;; 每项为 bash invocation 关联列表。变量动态重赋值后，依赖该变量的写目标
;; 应为 'unknown-write-target（fail-closed），而非按旧值解析为确定路径。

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

;; 静态赋值后再以动态值重赋：后续引用应取不可定，写目标为 unknown。
;; $DYNAMIC_VAR_GF_GUARD_999 未在环境中设置 -> expand 返回 #f。
(let ((calls (sh-guard-walk (bash->sh-stem "OUT=a.txt; OUT=$DYNAMIC_VAR_GF_GUARD_999; echo hi > \"$OUT\"")
               "/ws"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (let ((echo-inv (find-by-command calls "echo")))
    (check (field echo-inv 'command) => "echo")
    (check (field echo-inv 'write-target) => 'unknown-write-target)
  ) ;let
) ;let

;; 静态赋值后引用：写目标按静态值解析为确定路径（基线对照）。
(let ((calls (sh-guard-walk (bash->sh-stem "OUT=a.txt; echo hi > \"$OUT\"") "/ws")))
  (let ((echo-inv (find-by-command calls "echo"))
        (name (path-name (path "/ws/a.txt")))
       ) ;
    (check (field echo-inv 'command) => "echo")
    (check (path-name (path (field echo-inv 'write-target))) => name)
  ) ;let
) ;let

;; 命令替换赋值（动态）覆盖静态值：后续写目标为 unknown。
(let ((calls (sh-guard-walk (bash->sh-stem "OUT=a.txt; OUT=$(date); echo hi > \"$OUT\"")
               "/ws"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (let ((echo-inv (find-by-command calls "echo")))
    (check (field echo-inv 'command) => "echo")
    (check (field echo-inv 'write-target) => 'unknown-write-target)
  ) ;let
) ;let

(check-report)
