;; pi-batch-sequential?
;; 判断工具批次是否应整批串行执行：全局 tool-execution 为 sequential，
;; 或批次内任一工具定义声明 execution-mode 'sequential。
;;
;; 语法
;; ----
;; (pi-batch-sequential? tool-calls opt-config)
;;
;; 参数
;; ----
;; tool-calls : list?，待执行的工具调用块列表。
;; opt-config : (or list? pi-config? #f)，可选的 Agent 配置。
;;
;; 返回值
;; ----
;; boolean?，#t 表示整批串行；#f 表示可并行分发。

(import (scheme base)
  (liii check)
  (liii pi agent tools)
  (liii pi ai config runtime)
  (liii pi ai tools definition)
) ;import

(check-set-mode! 'report-failed)

(define call-a '((id . "c1") (name . "toolA") (arguments)))

(define call-b '((id . "c2") (name . "toolB") (arguments)))

(define (make-def name mode)
  (pi-tool-definition name "d" '() (lambda args "ok") "" '() mode)
) ;define

;; 1. 缺省（无配置）：并行
(check (pi-batch-sequential? (list call-a call-b) #f) => #f)

;; 2. 全局 sequential：整批串行（alist 与 record 两种配置形态）
(check (pi-batch-sequential? (list call-a) '((tool-execution . sequential)))
  =>
  #t
) ;check
(check (pi-batch-sequential? (list call-a)
         (make-pi-config :tool-execution 'sequential)
       ) ;pi-batch-sequential?
  =>
  #t
) ;check

;; 3. 全局 parallel（默认）：并行
(check (pi-batch-sequential? (list call-a) (make-pi-config)) => #f)
(check (pi-batch-sequential? (list call-a) '((tool-execution . parallel)))
  =>
  #f
) ;check

;; 4. 批次内任一工具声明 execution-mode 'sequential：整批串行
(let ((cfg
        (list
          (cons 'tool-resolver
            (lambda (name)
              (if (equal? name "toolB") (make-def name 'sequential) (make-def name #f))
            ) ;lambda
          ) ;cons
        ) ;list
      ) ;cfg
     ) ;
  (check (pi-batch-sequential? (list call-a call-b) cfg) => #t)
  (check (pi-batch-sequential? (list call-a) cfg) => #f)
) ;let

;; 5. resolver 返回 #f（未知工具）不触发串行
(let ((cfg (list (cons 'tool-resolver (lambda (name) #f)))))
  (check (pi-batch-sequential? (list call-a call-b) cfg) => #f)
) ;let

(check-report)
