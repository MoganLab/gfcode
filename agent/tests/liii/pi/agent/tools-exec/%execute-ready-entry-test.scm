;; %execute-ready-entry
;; 执行 ready 条目：只跑工具本身、不发事件，异常转为该调用的错误结果
;; 不中断整批；cwd 快照透传给执行器 opts。
;;
;; 语法
;; ----
;; (%execute-ready-entry entry emit timeout opt-config cwd)
;;
;; 参数
;; ----
;; entry : list?，preflight 产出的 ready 条目（call/state/args/settled）。
;; emit : (or procedure? #f)，事件派发过程（bash on-update 用）。
;; timeout : real?，工具执行超时时间（秒）。
;; opt-config : list?，可含 execute-tool-call 等配置。
;; cwd : (or string? #f)，批次 cwd 快照；非 #f 时执行器收到的 opts
;;       含 :cwd 快照，#f 时不注入（工具各自取当前目录）。
;;
;; 返回值
;; ----
;; pair?，(raw-res . duration-ms)。工具抛异常时 raw-res 为错误
;; pi-tool-result（不向外传播异常），duration-ms 为非负整数。

(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (liii pi ai tools result)
  (liii pi agent tools-exec)
  (liii pi agent tools-shared)
) ;import

(check-set-mode! 'report-failed)

(define (make-ready id name)
  (let ((call (list (cons 'id id) (cons 'name name) (cons 'arguments '()))))
    (list (cons 'call call)
      (cons 'state 'ready)
      (cons 'args '())
      (cons 'settled #f)
    ) ;list
  ) ;let
) ;define

;; 1. cwd 快照透传：执行器收到的 opts 含 :cwd 快照
(let* ((seen-opts #f)
       (cfg
         (list (cons 'execute-tool-call
                 (lambda (name args . opts) (set! seen-opts opts) (pi-tool-result "ok" #f))
               ) ;cons
         ) ;list
       ) ;cfg
       (outcome (%execute-ready-entry (make-ready "c1" "write") #f 10 cfg "/snapshot/dir")
       ) ;outcome
      ) ;
  (check (pi-tool-result-is-error (car outcome)) => #f)
  (check-true (integer? (cdr outcome)))
  (let ((tail (memq :cwd seen-opts)))
    (check-true (pair? tail))
    (check (cadr tail) => "/snapshot/dir")
  ) ;let
) ;let*

;; 2. cwd 为 #f：不注入 :cwd（串行/inline 回退路径现状）
(let* ((seen-opts #f)
       (cfg
         (list (cons 'execute-tool-call
                 (lambda (name args . opts) (set! seen-opts opts) (pi-tool-result "ok" #f))
               ) ;cons
         ) ;list
       ) ;cfg
       (outcome (%execute-ready-entry (make-ready "c2" "write") #f 10 cfg #f))
      ) ;
  (check (pi-tool-result-is-error (car outcome)) => #f)
  (check-false (memq :cwd seen-opts))
) ;let*

;; 3. 工具异常转为错误结果，不向外传播；duration 仍为数值
(let* ((cfg
         (list (cons 'execute-tool-call
                 (lambda (name args . opts) (error 'boom "tool exploded"))
               ) ;cons
         ) ;list
       ) ;cfg
       (outcome (%execute-ready-entry (make-ready "c3" "write") #f 10 cfg #f))
      ) ;
  (check (pi-tool-result? (car outcome)) => #t)
  (check (pi-tool-result-is-error (car outcome)) => #t)
  (check-true (integer? (cdr outcome)))
  ;; 错误文本拆包 (error 'boom "...") 的嵌套 info（#259）
  (check (pi-extract-tool-result-text (car outcome)) => "boom: tool exploded")
) ;let*

;; 4. s7 原生 type-error：错误文本为插值后的可读消息，非原始格式串
(let* ((cfg
         (list (cons 'execute-tool-call (lambda (name args . opts) (assoc 'isError "foo")))
         ) ;list
       ) ;cfg
       (outcome (%execute-ready-entry (make-ready "c4" "write") #f 10 cfg #f))
       (text (pi-extract-tool-result-text (car outcome)))
      ) ;
  (check (pi-tool-result-is-error (car outcome)) => #t)
  (check-true (string-contains text "type-error: assoc"))
  (check-true (string-contains text "association list"))
  (check-false (string-contains text "~A"))
) ;let*

(check-report)
