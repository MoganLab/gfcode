;; plan-path 移除回归
;; --path 参数已移除：扩展不再注册 --path 标志，参数校验不再接受 plan-path，
;; 单独使用 --path 落入 unknown-flags（或经位置参数进入 messages），不再写入文件。
;;
;; 语法
;; ----
;; (extension api . ignored)
;;
;; 参数
;; ----
;; api : extension-api?
;;
;; 返回值
;; ----
;; 扩展加载成功；扩展不再注册 --path 标志；--plan --path plan.md 不再设置
;; plan-path 字段（保持 #f），且 --path 进入 unknown-flags 或位置参数。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii string)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
  (liii pi code cli args)
  (liii pi code cli args query)
) ;import
(check-set-mode! 'report-failed)

(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  (check-false (find-extension-flag reg "--path"))
  (with-extension-registry reg
    (lambda ()
      ;; --plan --path plan.md：plan-path 不再被设置（保持默认 #f）
      (let ((parsed (parse-pi-args '("--plan" "--path" "plan.md"))))
        (check (pi-args-ref parsed 'plan-path) => #f)
        (check (pi-args-ref parsed 'plan) => #t)
      ) ;let
      ;; --plan --path docs/plan.md 任务：plan-path 仍为 #f
      (let* ((parsed (parse-pi-args '("--plan" "--path" "docs/plan.md"
                                      "设计登录流程"))
             ) ;parsed
             (messages (pi-args-ref parsed 'messages))
            ) ;
        (check (pi-args-ref parsed 'plan-path) => #f)
        (check-true (pair? messages))
      ) ;let*
    ) ;lambda
  ) ;with-extension-registry
) ;let*

(check-report)
