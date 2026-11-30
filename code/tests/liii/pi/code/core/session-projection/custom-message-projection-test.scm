;; custom-message-projection
;; display 只控制显示，隐藏消息仍进入模型上下文。
;;
;; 语法
;; ----
;; (pi-build-session-projection entries leaf-id)
;;
;; 参数
;; ----
;; entries : 包含状态、未知类型及扩展消息的分支。leaf-id : 选定叶子。
;;
;; 返回值
;; ----
;; 只有扩展消息映射为 user；未知类型计入诊断。

(import (scheme base)
  (liii check)
  (liii json)
  (liii pi ai message)
  (liii pi code core session-projection)
) ;import
(check-set-mode! 'report-failed)

(define root
  '(("type" . "custom") ("id" . "s") ("parentId" . null) ("data" . "private"))
) ;define

(define unknown '(("type" . "future") ("id" . "u") ("parentId" . "s")))

(define (project content)
  (let* ((note `(("type" . "custom_message")
                 ("customType" . "plan")
                 ("id" . "m")
                 ("parentId" . "u")
                 ("display" . false)
                 ("content" . ,content))
         ) ;note
         (entries (list root unknown note))
        ) ;
    (let*-values (((msgs state diag) (pi-build-session-projection entries "m")))
      (check (cdr (assoc 'skipped-unknown-types diag)) => '("future"))
      (map pi-user-message-content msgs)
    ) ;let*-values
  ) ;let*
) ;define
(check (project "") => '(""))
(check (project 'null) => '(""))
(check (project #()) => '(""))

(define blocks
  (string->json "[{\"type\":\"text\",\"text\":\"A\"},{\"type\":\"image\",\"data\":\"AA==\",\"mimeType\":\"image/png\"}]"
  ) ;string->json
) ;define
(check (map pi-block->json (car (project blocks))) => (vector->list blocks))

(check-report)
