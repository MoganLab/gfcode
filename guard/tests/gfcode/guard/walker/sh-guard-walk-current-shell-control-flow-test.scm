;; sh-guard-walk-current-shell-control-flow
;; 当前 shell 控制流（if/while/for/case）体的 cd/变量副作用外泄：不再按子
;; shell 恢复入口态，而是保守合并各分支终态，不一致时 cwd/变量标记未知，
;; 使后续相对写目标 fail-closed。分支调用仍按其入口 cwd/变量解析。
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
;; 每项为 bash invocation 关联列表。分支终态不一致时后续写目标为
;; 'unknown-write-target（fail-closed）；分支一致则按确定 cwd/变量解析。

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

;; ---- sh-if ----

;; 两个分支 cd 同一目录：终态一致 -> 后续写目标按新 cwd 解析到工作区外。
(let ((calls (sh-guard-walk (bash->sh-stem "if true; then cd ..; else cd ..; fi; touch a.txt")
               "/ws"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (let ((inv (find-by-command calls "touch")))
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => (path-name (path-parent (path "/ws"))))
  ) ;let
) ;let

;; 两个分支 cd 不同目录：终态不一致 -> 后续写目标 unknown。
(let ((calls (sh-guard-walk (bash->sh-stem "if true; then cd sub; else cd other; fi; touch a.txt")
               "/ws"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (check (field (find-by-command calls "touch") 'write-target)
    =>
    'unknown-write-target
  ) ;check
) ;let

;; 仅 then 分支 cd（else 为 noop）：终态不一致 -> 后续写目标 unknown。
(let ((calls (sh-guard-walk (bash->sh-stem "if true; then cd sub; fi; touch a.txt") "/ws")
      ) ;calls
     ) ;
  (check (field (find-by-command calls "touch") 'write-target)
    =>
    'unknown-write-target
  ) ;check
) ;let

;; cond 的 cd 外泄到 then：then 内写目标按 cond 后 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "if cd sub; then touch a.txt; fi") "/ws"))
     ) ;
  (let ((inv (find-by-command calls "touch")))
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => "sub")
  ) ;let
) ;let

;; ---- sh-while ----

;; while 体 cd：迭代 0 次或多次终态不确定 -> 后续写目标 unknown。
(let ((calls (sh-guard-walk (bash->sh-stem "while true; do cd sub; break; done; touch a.txt")
               "/ws"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (check (field (find-by-command calls "touch") 'write-target)
    =>
    'unknown-write-target
  ) ;check
) ;let

;; while 体不改变 cwd：终态一致 -> 后续写目标按原 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "while true; do echo x; break; done; touch a.txt")
               "/ws"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (let ((inv (find-by-command calls "touch")))
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

;; ---- sh-for ----

;; for 体 cd：迭代 0 次或多次终态不确定 -> 后续写目标 unknown。
(let ((calls (sh-guard-walk (bash->sh-stem "for x in a; do cd sub; done; touch a.txt") "/ws")
      ) ;calls
     ) ;
  (check (field (find-by-command calls "touch") 'write-target)
    =>
    'unknown-write-target
  ) ;check
) ;let

;; for 体不改变 cwd：终态一致 -> 后续写目标按原 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "for x in a; do echo x; done; touch a.txt") "/ws")
      ) ;calls
     ) ;
  (let ((inv (find-by-command calls "touch")))
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

;; ---- sh-case ----

;; case 分支 cd 不同目录：终态不一致 -> 后续写目标 unknown。
(let ((calls (sh-guard-walk (bash->sh-stem "case $x in a) cd sub;; b) cd other;; esac; touch a.txt")
               "/ws"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (check (field (find-by-command calls "touch") 'write-target)
    =>
    'unknown-write-target
  ) ;check
) ;let

;; case 分支不改变 cwd：终态一致 -> 后续写目标按原 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "case $x in a) echo x;; esac; touch a.txt") "/ws")
      ) ;calls
     ) ;
  (let ((inv (find-by-command calls "touch")))
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

(check-report)
