;; sh-guard-walk-loop-iteration
;; 循环体多次迭代的状态传播：for 每项顺序执行、while 定点分析，使后续迭代
;; 的写目标按上一轮后的 cwd/变量解析。此前体仅从入口态分析一次，后迭代
;; 写目标被忽略。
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
;; for 多项列表中后项迭代体从上一项后的状态分析，其写目标按累积 cwd 解析；
;; while 体定点分析，未收敛（cd 累积发散）时终态未知、后续写 fail-closed，
;; 但各轮写目标仍参与裁决。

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
  (let ((all (find-all-by-command calls name)))
    (if (null? all) (error 'test-error "command not found") (car all))
  ) ;let
) ;define

(define (target-name inv)
  (path-name (path (field inv 'write-target)))
) ;define

(define (target-parent-name inv)
  (path-name (path-parent (path (field inv 'write-target))))
) ;define

;; for 两项：第一项 cd .. 后，第二项 touch x 按新 cwd 解析到 ws 父目录外。
(let ((calls (sh-guard-walk (bash->sh-stem "for i in a b; do touch x; cd ..; done") "/ws")
      ) ;calls
     ) ;
  (let ((touches (find-all-by-command calls "touch")))
    (check (length touches) => 2)
    ;; 第一次 touch 在 ws 内。
    (check (target-parent-name (car touches)) => "ws")
    ;; 第二次 touch 在 ws 父目录外。
    (check (target-parent-name (cadr touches))
      =>
      (path-name (path-parent (path "/ws")))
    ) ;check
  ) ;let
) ;let

;; for 单项 cd 外泄：体顺序执行一次，后续写目标按新 cwd 解析到子目录。
(let ((calls (sh-guard-walk (bash->sh-stem "for x in a; do cd sub; done; touch a.txt") "/ws")
      ) ;calls
     ) ;
  (let ((inv (find-by-command calls "touch")))
    (check (target-parent-name inv) => "sub")
  ) ;let
) ;let

;; for 体不改变 cwd：终态与入口一致，后续写按原 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "for x in a; do echo x; done; touch a.txt") "/ws")
      ) ;calls
     ) ;
  (let ((inv (find-by-command calls "touch")))
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

;; while 体 cd 发散：定点分析未收敛，后续写 unknown（fail-closed）。
(let ((calls (sh-guard-walk (bash->sh-stem "while true; do cd sub; done; touch a.txt") "/ws")
      ) ;calls
     ) ;
  (check (field (find-by-command calls "touch") 'write-target)
    =>
    'unknown-write-target
  ) ;check
) ;let

;; while 体不改变 cwd：定点收敛，后续写按原 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "while true; do echo x; done; touch a.txt") "/ws")
      ) ;calls
     ) ;
  (let ((inv (find-by-command calls "touch")))
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

;; while 两轮 cd 后 touch：第二轮 touch 按第一轮后 cwd 解析到工作区外。
(let ((calls (sh-guard-walk (bash->sh-stem "while true; do touch x; cd ..; done") "/ws")
      ) ;calls
     ) ;
  (let ((touches (find-all-by-command calls "touch")))
    (check (>= (length touches) 2) => #t)
    ;; 第一轮 touch 在 ws 内。
    (check (target-parent-name (car touches)) => "ws")
    ;; 第二轮 touch 在 ws 父目录外。
    (check (target-parent-name (cadr touches))
      =>
      (path-name (path-parent (path "/ws")))
    ) ;check
  ) ;let
) ;let

;; while 零次迭代状态不可丢弃：v=.. 进入，体 v=safe 收敛于 safe，但条件可能为假
;; 循环体一次也不执行，退出时 v 取 v 或 safe 之一 -> 合并为未知，后续写 fail-closed。
(let ((calls (sh-guard-walk (bash->sh-stem "v=..; while false; do v=safe; done; echo ok > $v")
               "/ws"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (let ((inv (find-by-command calls "echo")))
    (check (field inv 'write-target) => 'unknown-write-target)
  ) ;let
) ;let

;; while 体不改变状态：零次迭代与体后状态一致（均 v=..），合并后仍确定。
(let ((calls (sh-guard-walk (bash->sh-stem "v=..; while true; do echo x; done; echo ok > $v/a.txt")
               "/ws/sub"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (let ((inv
          (let ((all (find-all-by-command calls "echo")))
            (list-ref all (- (length all) 1))
          ) ;let
        ) ;inv
       ) ;
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

(check-report)
