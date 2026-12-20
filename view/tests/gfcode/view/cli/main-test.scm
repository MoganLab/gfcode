;; main
;; gf view 子命令入口，去掉命令前缀，检测终端并调用 run-view-cli。
;;
;; 语法
;; ----
;; (main)
;;
;; 参数
;; ----
;; 无；通过 command-line 读取参数。
;;
;; 返回值
;; ----
;; 不返回，以 run-view-cli 的状态码退出。

(import (scheme base)
  (liii check)
  (liii list)
  (liii path)
  (liii string)
  (liii subprocess run)
  (liii sys)
  (gfcode view cli)
) ;import
(check-set-mode! 'report-failed)

(check-true (procedure? main))

(define root
  (find (lambda (dir) (path-file? (path-join dir "gfproject.json")))
    (vector->list (path-parents (path (library-file))))
  ) ;find
) ;define

(define (invoke . args)
  (%run-values (append (list (executable) "view") args)
    :cwd     (path->string root)
    :stdin   'null
    :timeout 30
  ) ;%run-values
) ;define

(let-values (((out err status) (invoke "--help")))
  (check status => 0)
  (check-true (string-contains? out "gf view <file.md>"))
  (check-true (string-contains? out "gf view --ref <ref>"))
) ;let-values
(let-values (((out err status) (invoke "README.md")))
  (check status => 0)
  (check-true (string-contains? out "# gfcode"))
  (check-false (string-contains? out "\x1b;["))
) ;let-values
(let-values (((out err status) (invoke "gfproject.json")))
  (check status => 2)
  (check-true (string-contains? err ".md"))
) ;let-values

(let-values (((out err status) (invoke "--ref")))
  (check status => 2)
  (check out => "")
  (check-true (string-contains? err "--ref"))
) ;let-values
(let-values (((out err status) (invoke "--ref" "gf-view-no-such-ref")))
  (check status => 1)
  (check out => "")
  (check-true (string-contains? err "git diff"))
) ;let-values

(check-report)
