;; %worker-cfg-with-session-id
;; 将内存会话标识绑定到 worker 配置。
;;
;; 语法
;; ----
;; (%worker-cfg-with-session-id cfg id)
;;
;; 参数
;; ----
;; cfg 为配置列表；id 为会话标识或 #f，不使用本地文件路径。
;;
;; 返回值
;; ----
;; 返回含新标识的配置；未提供 id 时保持原配置。

(import (scheme base) (liii check) (liii list) (gfcode app interactive worker))
(check-set-mode! 'report-failed)
(let* ((cfg '((session-id . "old-id") (provider . "openai")))
       (out (%worker-cfg-with-session-id cfg "new-id"))
      ) ;
  (check (%worker-cfg-with-session-id cfg #f) => cfg)
  (check (cdr (assoc 'provider out)) => "openai")
  (check
    (count (lambda (p) (eq? (car p) 'session-id)) out)
    =>
    1
  ) ;check
  (check (cdr (assoc 'session-id out)) => "new-id")
) ;let*

(check-report)
