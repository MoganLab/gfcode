;; extension
;; plan-mode 扩展入口：注册 --plan 标志、/plan 与 /todos 命令及会话事件钩子。
;;
;; 语法
;; ----
;; (extension api . ignored)
;;
;; 参数
;; ----
;; api : extension-api?
;; 扩展宿主 API 实例。
;;
;; ignored : list（可选）
;; 忽略的可选参数。
;;
;; 返回值
;; ----
;; string
;; 加载标记 "plan-mode-loaded"。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
) ;import
(check-set-mode! 'report-failed)
(let* ((api (make-extension-api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
      ) ;
  (check (pair? res) => #t)
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
) ;let*

(check-report)
