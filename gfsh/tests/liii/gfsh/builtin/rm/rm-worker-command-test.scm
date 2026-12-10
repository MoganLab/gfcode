;; rm-worker-command
;; 在运行中的 Goldfish 下执行 Scheme 回收程序，不经过 shell。
;;
;; 语法
;; ----
;; (rm-worker-command args)
;;
;; 参数
;; ----
;; args：展开后的参数列表。
;;
;; 返回值
;; ----
;; 独立的 argv 列表，保留参数边界。

(import (scheme base) (liii check) (liii gfsh builtin rm) (liii subprocess run))
(let ((args '("-f" "--" "")))
  (check (list-tail (rm-worker-command args) 4) => args)
  (check (run (rm-worker-command '("-f")) :timeout 10) => 0)
  (check (run (rm-worker-command args) :timeout 10) => 1)
) ;let

(check-report)
