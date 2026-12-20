;; restore-state
;; 从活动分支条目恢复规划状态。
;;
;; 语法
;; ----
;; (restore-state entries tools flag [model])
;;
;; 参数
;; ----
;; entries : list 分支上有序条目列表。
;;
;; tools : list 当前可用工具名列表。
;;
;; flag : boolean 是否以规划态启动。
;; model : 可选的 (provider . model-id)，仅用于新建规划态，不覆盖分支上的快照。
;;
;; 返回值
;; ----
;; plan-state
;; 最近规划状态；执行边界之前的完成标记不影响新清单。
;; 旧快照中缺少模型字段或模型字段无效时，saved-model 返回 #f。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (liii json) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define tools '("bash" "read" "write"))

(define plan
  (accept-plan (toggle-plan initial-state tools) '("Inspect README" "Run tests"))
) ;define

(define exec (start-execution plan))

(define (entry state)
  (list '("type" . "custom")
    '("customType" . "plan-mode")
    (cons "data" (snapshot state))
  ) ;list
) ;define

(define boundary
  '(("type" . "custom_message") ("customType" . "plan-mode-execute"))
) ;define

(define msg
  (string->json "{\"type\":\"message\",\"message\":{\"role\":\"assistant\",\"content\":[{\"type\":\"text\",\"text\":\"[DONE:1]\"}]}}"
  ) ;string->json
) ;define
(let ((s (restore-state (list (entry exec) boundary msg (entry plan) (entry exec) boundary)
           '("read")
           #f
         ) ;restore-state
      ) ;s
     ) ;
  (check (saved-tools s) => '("read"))
  (check (map cdr (todos s)) => '(#f #f))
  (check (map cdr (todos (mark-progress s "[DONE:1] [DONE:1] [DONE:9]" #f)))
    =>
    '(#t #f)
  ) ;check
) ;let
(check
  (map cdr (todos (restore-state (list (entry exec) boundary msg) tools #f)))
  =>
  '(#t #f)
) ;check
(check (finished? (mark-progress exec "All steps are done." #t)) => #t)
(let ((s (restore-state (list (string->json "{\"type\":\"custom\",\"customType\":\"plan-mode\",\"data\":{\"enabled\":true}}"
                              ) ;string->json
                        ) ;list
           tools
           #f
         ) ;restore-state
      ) ;s
     ) ;
  (check (planning? s) => #t)
  (check (saved-tools s) => tools)
  (check (todos s) => '())
) ;let

(check-report)
