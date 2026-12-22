;; sh-guard-walk-loop-bound-fail-closed
;; 循环达到迭代上限未收敛时 fail-closed：不丢弃后续迭代的写目标，追加
;; unknown-write-target 使策略拦截；循环后 cwd/变量标为未知，后续相对写
;; 亦 fail-closed。
;;
;; 语法
;; ----
;; (sh-guard-walk ast (cwd "."))
;; (sh-guard-check-bash command cwd policy)
;;
;; 参数
;; ----
;; ast : pair?
;; bash->sh-stem 产生的 sh-stem。
;;
;; cwd : string?
;; 可选工作目录，用于解析相对写目标。
;;
;; policy : sh-guard-policy?
;; 当前策略快照。
;;
;; 返回值
;; ----
;; sh-guard-walk 发散循环返回含 'unknown-write-target 的调用列表，且后续
;; 相对写为 'unknown-write-target；策略层整体 block。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii json)
  (liii tempfile)
  (liii gfsh parser)
  (gfcode guard config)
  (gfcode guard walker)
  (gfcode guard tool-adapter)
  (gfcode guard workspace)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define default-policy
  (sh-guard-parse-policy
    (string->json (path-read-text (path (sh-guard-default-policy-path))))
  ) ;sh-guard-parse-policy
) ;define

(define (effect decision)
  (sh-guard-decision-effect decision)
) ;define

(define (field invocation key)
  (cdr (assq key invocation))
) ;define

;; 发散 while 后接相对写：循环后 cwd 未知 -> 后续写目标 unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "while read x; do cd ..; done; touch after.txt")
               "/ws/a/b/c"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (let ((inv
          (let loop
            ((r calls))
            (cond ((null? r) #f)
                  ((equal? (field (car r) 'command) "touch") (car r))
                  (else (loop (cdr r)))
            ) ;cond
          ) ;let
        ) ;inv
       ) ;
    (check (and inv (field inv 'write-target)) => 'unknown-write-target)
  ) ;let
) ;let

;; 未收敛循环的调用列表中包含 unknown-write-target（覆盖未分析迭代）。
(let ((calls (sh-guard-walk (bash->sh-stem "while read x; do cd ..; touch in-loop.txt; done")
               "/ws/a/b/c"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (check
    (and
      (member 'unknown-write-target (map (lambda (c) (field c 'write-target)) calls))
      #t
    ) ;and
    =>
    #t
  ) ;check
) ;let

;; 深层临时目录内嵌套工作区：循环 4 次以上才逃逸出 tmpdir 前缀，策略须 fail-closed block。
(let* ((tmp-root (make-temp-dir "gf-loop-bound-"))
       (nested-ws
         (path->string
           (path-join
             (path
               (path-join (path (path-join (path tmp-root) "a")) "b")
             ) ;path
             "ws"
           ) ;path-join
         ) ;path->string
       ) ;nested-ws
      ) ;
  (path-mkdir nested-ws :parents #t :exist-ok #t)
  (check (effect (sh-guard-check-bash "while read x; do cd ..; touch escaped.txt; done"
                   nested-ws
                   default-policy
                 ) ;sh-guard-check-bash
         ) ;effect
    =>
    'block
  ) ;check
) ;let*

;; 收敛循环不受影响：体不改变 cwd，循环后相对写仍按原 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "while read x; do echo $x; done; touch ok.txt")
               "/ws"
             ) ;sh-guard-walk
      ) ;calls
     ) ;
  (let ((inv
          (let loop
            ((r calls))
            (cond ((null? r) #f)
                  ((equal? (field (car r) 'command) "touch") (car r))
                  (else (loop (cdr r)))
            ) ;cond
          ) ;let
        ) ;inv
       ) ;
    (check (and inv (string? (field inv 'write-target))) => #t)
  ) ;let
) ;let

(check-report)
