;; sh-guard-walk-while-cond-reanalysis
;; while 条件每轮定点转换均重新求值：条件内的写操作在各可达状态下被分析，
;; 其 cwd/变量副作用在分析体前传播。此前条件只分析一次，后迭代条件中的写
;; 目标被漏检。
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
;; sh-guard-walk 返回各轮条件与体的调用；条件写目标在各轮状态均被解析。
;; 策略层对条件写逃逸工作区/tmpdir 前缀的命令返回 block。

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

;; 条件 touch 第一轮在 ws 内：收敛时（cd 无）条件调用被分析。
(let ((calls (sh-guard-walk (bash->sh-stem "while touch a.txt; do echo hi; done") "/ws")
      ) ;calls
     ) ;
  (let ((touch
          (let loop
            ((r calls))
            (cond ((null? r) #f)
                  ((equal? (field (car r) 'command) "touch") (car r))
                  (else (loop (cdr r)))
            ) ;cond
          ) ;let
        ) ;touch
       ) ;
    (check (and touch (field touch 'command)) => "touch")
  ) ;let
) ;let

;; 条件含 cd 副作用：体从 cond 后 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "while cd sub; do touch a.txt; done") "/ws")
      ) ;calls
     ) ;
  (let ((touch
          (let loop
            ((r calls))
            (cond ((null? r) #f)
                  ((equal? (field (car r) 'command) "touch") (car r))
                  (else (loop (cdr r)))
            ) ;cond
          ) ;let
        ) ;touch
       ) ;
    ;; touch 体分析从 cond 后 cwd（含 sub）解析为字符串路径。
    (check (and touch (string? (field touch 'write-target))) => #t)
  ) ;let
) ;let

;; 深层临时目录嵌套工作区：条件 touch 在后续 cd .. 后逃逸 tmpdir -> block。
(let* ((tmp-root (make-temp-dir "gf-wcond-"))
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
  (check (effect (sh-guard-check-bash "while touch escaped.txt; do cd ..; done"
                   nested-ws
                   default-policy
                 ) ;sh-guard-check-bash
         ) ;effect
    =>
    'block
  ) ;check
) ;let*

;; 条件写始终落在 tmpdir 内且无 cd 时保持 allow（不误伤安全循环）。
(let* ((tmp-root (make-temp-dir "gf-wcond-safe-"))
       (nested-ws (path->string (path-join (path tmp-root) "ws")))
      ) ;
  (path-mkdir nested-ws :parents #t :exist-ok #t)
  (check (effect (sh-guard-check-bash "while touch escaped.txt; do true; done"
                   nested-ws
                   default-policy
                 ) ;sh-guard-check-bash
         ) ;effect
    =>
    'allow
  ) ;check
) ;let*

(check-report)
