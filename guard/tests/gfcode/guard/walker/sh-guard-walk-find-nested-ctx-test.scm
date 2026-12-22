;; sh-guard-walk-find-nested-ctx
;; 验证 find 内嵌命令（-exec）的分析上下文继承父 cwd 的 known 状态与变量绑定。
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
;; 每项为 bash invocation 关联列表。父 cwd 未知时，内嵌命令的相对写目标
;; 应为 'unknown-write-target；父 cwd 已知时内嵌命令按 cwd 解析确定路径。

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

;; 按命令名取调用列表中首条匹配的 invocation。

(define (find-by-command calls name)
  (let loop
    ((rest calls))
    (cond ((null? rest) (error 'test-error "command not found"))
          ((equal? (field (car rest) 'command) name) (car rest))
          (else (loop (cdr rest)))
    ) ;cond
  ) ;let
) ;define

;; 写目标的 basename / 父目录 basename（跨平台分隔符）。

(define (entry-name inv)
  (let ((t (field inv 'write-target)))
    (if (and (pair? t) (eq? (car t) 'entry))
      (path-name (path (cdr t)))
      (path-name (path t))
    ) ;if
  ) ;let
) ;define

(define (entry-parent-name inv)
  (let ((t (field inv 'write-target)))
    (if (and (pair? t) (eq? (car t) 'entry))
      (path-name (path-parent (path (cdr t))))
      (path-name (path-parent (path t)))
    ) ;if
  ) ;let
) ;define

;; ---- 父 cwd 已知：内嵌命令按 cwd 解析相对写目标 ----

;; find src -exec rm sub/a ;：父 cwd /ws 已知，内嵌 rm 的相对写目标
;; 解析到 ws 下 sub/a。
(let ((calls (sh-guard-walk (bash->sh-stem "find src -exec rm sub/a \\;") "/ws")))
  (let ((rm-inv (find-by-command calls "rm")))
    (check (field rm-inv 'command) => "rm")
    (check (entry-name rm-inv) => "a")
    (check (entry-parent-name rm-inv) => "sub")
  ) ;let
) ;let

;; ---- 父 cwd 未知：内嵌命令继承未知 cwd ----

;; cd 到动态目录后 find -exec rm sub/a ;：父 cwd 未知，内嵌 rm 的相对静态
;; 写目标应为 unknown-write-target（不再按旧 cwd 误解析为确定路径）。
(let ((calls (sh-guard-walk (bash->sh-stem "cd $D && find . -exec rm sub/a \\;") "/ws")
      ) ;calls
     ) ;
  (let ((rm-inv (find-by-command calls "rm")))
    (check (field rm-inv 'command) => "rm")
    (check (field rm-inv 'write-target) => 'unknown-write-target)
  ) ;let
) ;let

;; cd 到动态目录后 -execdir：本就标 cwd 未知，相对写目标为 unknown。
(let ((calls (sh-guard-walk (bash->sh-stem "cd $D && find . -execdir rm sub/a \\;") "/ws")
      ) ;calls
     ) ;
  (let ((rm-inv (find-by-command calls "rm")))
    (check (field rm-inv 'command) => "rm")
    (check (field rm-inv 'write-target) => 'unknown-write-target)
  ) ;let
) ;let

;; ---- 父 cwd 已知：内嵌 cp 的相对目的地按 cwd 解析 ----

;; find src -exec cp src sub/c ;：父 cwd 已知时内嵌 cp 的相对目的地解析到
;; ws 下 sub/c，证明嵌套上下文继承了父 cwd（否则会误判 unknown）。
(let ((calls (sh-guard-walk (bash->sh-stem "find src -exec cp src sub/c \\;") "/ws"))
     ) ;
  (let ((cp-inv (find-by-command calls "cp")))
    (check (field cp-inv 'command) => "cp")
    (check-true (string? (field cp-inv 'write-target)))
    (check (entry-name cp-inv) => "c")
    (check (entry-parent-name cp-inv) => "sub")
  ) ;let
) ;let

(check-report)
