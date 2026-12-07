;; browser-login
;; 用本地站点和虚拟终端验证浏览器 OAuth 双入口。
;;
;; 语法
;; ----
;; gf test code/tests/e2e/browser-login-test.scm
;;
;; 参数
;; ----
;; 无。测试创建独立临时配置目录。
;;
;; 返回值
;; ----
;; 验证两入口共享凭证，拒绝授权和落盘失败返回非零。
(import (liii check) (liii sys) (liii subprocess))
(check-set-mode! 'report-failed)
(let* ((root (if (file-exists? "gfproject.json") "." ".."))
       (child (process-spawn (list "python3" "code/tests/e2e/browser-login-stub.py" (executable))
                :cwd root
              ) ;process-spawn
       ) ;child
      ) ;
  (check (process-wait child 60000) => 0)
  (process-close child)
) ;let*

(check-report)
