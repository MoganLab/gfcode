;; rm-worker-command
;; 为 gfsh rm 构造独立 argv；不使用系统 rm 或 shell 拼接路径。
;;
;; 语法
;; ----
;; (rm-worker-command args)
;;
;; 参数
;; ----
;; args：展开后的字符串列表。
;;
;; 返回值
;; ----
;; 启动回收程序的参数列表，保留所有操作数边界。

(import (scheme base)
  (liii check)
  (liii gfsh builtin rm)
  (liii path)
  (liii subprocess)
) ;import
(check-set-mode! 'report-failed)
(let* ((args '("--" "a b" "-file"))
       (cmd (rm-worker-command args))
       (worker (path (list-ref cmd 2)))
       (domain
         (path-parent (path-parent (path-parent (path-parent worker))))
       ) ;domain
       (tests (path->string (path-join domain "tests/rm_test.py")))
      ) ;
  (check (list-tail cmd 3) => args)
  (check (path-file? worker) => #t)
  (check (run (list (car cmd) "-I" tests)) => 0)
) ;let*

(check-report)
