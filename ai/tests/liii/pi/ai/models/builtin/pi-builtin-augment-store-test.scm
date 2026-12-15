;; pi-builtin-augment-store
;; 将特定服务商的内置模型目录补进 models-store，供模型列表显示。
;;
;; 语法
;; ----
;; (pi-builtin-augment-store models-store provider)
;;
;; 参数
;; ----
;; models-store : list?
;; 当前的模型存储关联列表。
;;
;; provider : string? 或 symbol?
;; 服务商标识符。
;;
;; 返回值
;; ----
;; list?
;; 补齐该服务商内置模型后的模型存储列表。

(import (liii check)
  (liii pi ai models builtin)
  (only (liii pi ai providers registry) pi-provider-builtin-models)
) ;import

(check-set-mode! 'report-failed)

(define (%model-ids entry)
  (let ((models (cdr (assoc "models" (cdr entry)))))
    (map (lambda (m) (cdr (assoc "id" m))) models)
  ) ;let
) ;define

;; 1. 空 store 时为 zai 建立完整内置目录
(let ((aug (pi-builtin-augment-store '() "zai-coding-cn")))
  (check-true (pair? (assoc "zai-coding-cn" aug)))
  (check (length (%model-ids (assoc "zai-coding-cn" aug))) => 10)
  (check (car (%model-ids (assoc "zai-coding-cn" aug)))
    =>
    (cdr (assoc "id" (car (pi-provider-builtin-models "zai-coding-cn"))))
  ) ;check
) ;let

;; 2. 已有 store 条目时只补齐缺失模型，不重复
(let* ((builtin (pi-provider-builtin-models "zai-coding-cn"))
       (store
         (list
           (cons "zai-coding-cn"
             (list
               (cons "models"
                 (vector (list (cons "id" "glm-4.7")
                           (cons "baseUrl" "https://open.bigmodel.cn/api/anthropic")
                         ) ;list
                 ) ;vector
               ) ;cons
             ) ;list
           ) ;cons
         ) ;list
       ) ;store
       (aug (pi-builtin-augment-store store "zai-coding-cn"))
       (ids (%model-ids (assoc "zai-coding-cn" aug)))
      ) ;
  ;; 原有 glm-4.7 保持首项，其余内置模型按键序补齐且不重复
  (check (car ids) => "glm-4.7")
  (check (length ids) => (length builtin))
) ;let*

;; 2b. 同步目录供应商（minimax-cn）无内置目录，store 原样返回
(check (pi-builtin-augment-store '() "minimax-cn") => '())

;; 3. 未知 provider 保持不变
(check (pi-builtin-augment-store '() "unknown-provider") => '())

(check-report)
