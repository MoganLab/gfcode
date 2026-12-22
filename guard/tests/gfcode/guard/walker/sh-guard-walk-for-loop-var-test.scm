;; sh-guard-walk-for-loop-var
;; for 循环变量绑定：循环变量在分析体前绑定到每个静态已知项，动态项绑定 #f，
;; 确保不回退到环境变量。此前 walk-for 不绑定循环变量，$d 回退 getenv 可能
;; 产生错误放行路径。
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
;; 循环变量绑定到静态项时，体内引用按绑定值解析；动态项/空列表按 #f 或不分析。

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

(define (find-all-by-command calls name)
  (let loop
    ((rest calls) (acc '()))
    (cond ((null? rest) (reverse acc))
          ((equal? (field (car rest) 'command) name)
           (loop (cdr rest) (cons (car rest) acc))
          ) ;
          (else (loop (cdr rest) acc))
    ) ;cond
  ) ;let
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

;; 循环变量绑定静态项 ..：体内 $d/proof 解析到 ws 父目录外（即使环境有同名变量）。
(let ((saved-d (getenv "D")))
  (check-true (putenv "D" "."))
  (let ((calls (sh-guard-walk (bash->sh-stem "for d in ..; do echo ok > $d/guard-review-proof; done")
                 "/ws"
               ) ;sh-guard-walk
        ) ;calls
       ) ;
    (let ((inv (find-by-command calls "echo")))
      (check (field inv 'command) => "echo")
      (check (target-name inv) => "guard-review-proof")
      (check (target-parent-name inv) => (path-name (path-parent (path "/ws"))))
    ) ;let
  ) ;let
  (if (string? saved-d)
    (check-true (putenv "D" saved-d))
    (check-true (unsetenv "D"))
  ) ;if
) ;let

;; 循环变量绑定工作区内项 sub：体内 $d/proof 解析到工作区内子目录。
(let ((calls (sh-guard-walk (bash->sh-stem "for d in sub; do echo ok > $d/proof.txt; done")
               "/ws"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (let ((inv (find-by-command calls "echo")))
    (check (target-parent-name inv) => "sub")
  ) ;let
) ;let

;; 多项列表：每项各分析一次体，产生对应数量调用。
(let ((calls (sh-guard-walk (bash->sh-stem "for x in a b c; do echo $x; done") "/ws"))
     ) ;
  (check (length calls) => 3)
) ;let

;; 动态列表项（命令替换）：循环变量绑定 #f，体内引用标为动态（unknown-write-target）。
(let ((calls (sh-guard-walk (bash->sh-stem "for d in $(date); do echo ok > $d/proof; done")
               "/ws"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (let ((inv (find-by-command calls "echo")))
    (check (field inv 'write-target) => 'unknown-write-target)
  ) ;let
) ;let

;; 空列表：迭代 0 次，体不被分析，仅词表（空）无调用。
(let ((calls (sh-guard-walk (bash->sh-stem "for d in; do echo $d; done") "/ws")))
  (check calls => '())
) ;let

;; 循环变量不回退 getenv：未设环境变量时也不误用其他值。
(let ((calls (sh-guard-walk (bash->sh-stem "for uniq_var_gf_guard_12345 in ..; do echo > $uniq_var_gf_guard_12345/a; done"
                            ) ;bash->sh-stem
               "/ws"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (let ((inv (find-by-command calls "echo")))
    (check (target-parent-name inv) => (path-name (path-parent (path "/ws"))))
  ) ;let
) ;let

;; 词表在第一次迭代前展开：$v 在基准态展开为 ..，不受体内 v=safe 重赋值影响。
;; 第一项 x=safe（写目标在 ws 内），第二项 x=..（写目标在 ws 父目录外）。
(let ((calls (sh-guard-walk (bash->sh-stem "v=..; for x in safe $v; do v=safe; echo ok > $x; done")
               "/ws"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (let ((echos (find-all-by-command calls "echo")))
    (check (length echos) => 2)
    (check (target-parent-name (car echos)) => "ws")
    (check (target-parent-name (cadr echos))
      =>
      (path-name (path-parent (path "/ws")))
    ) ;check
  ) ;let
) ;let

(check-report)
