;; eval-builtin-rm
;; 回收文件或目录，不跟随末端链接。
;;
;; 语法
;; ----
;; (eval-builtin-rm args [move])
;;
;; 参数
;; ----
;; args：已展开的参数列表；move：可注入的回收操作。
;;
;; 返回值
;; ----
;; 成功返回 0；选项、路径或回收失败返回非零。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii path)
  (liii os)
  (liii tempfile)
  (liii subprocess run)
  (liii gfsh builtin rm)
  (liii uuid)
) ;import
(check-set-mode! 'report-failed)
(check (eval-builtin-rm '("-f")) => 0)
(check (eval-builtin-rm '()) => 1)
(check (eval-builtin-rm '("-x")) => 1)
(check (eval-builtin-rm '("-rf" "foo/.")) => 1)
(with-temp-dir
  (lambda (dir)
    (let* ((file (path->string (path-join dir "-file !")))
           (absent (path->string (path-join dir "no-file")))
           (seen '())
           (mock (lambda (p st) (set! seen (cons p seen)) 0))
          ) ;
      (path-write-text file "original")
      (check (eval-builtin-rm (list "-f" absent file) (lambda (p st) 1)) => 1)
      (check (path-read-text file) => "original")
      (check (eval-builtin-rm (list dir) mock) => 1)
      (check (eval-builtin-rm (list "-rf" "--" file absent dir) mock) => 0)
      (check seen => (list dir file))
      (unless (os-windows?)
        (let ((link (string-append dir "/link")))
          (check (run (list "/bin/ln" "-s" absent link) :timeout 5) => 0)
          (check (eval-builtin-rm (list link) mock) => 0)
          (check (car seen) => link)
          (path-write-text absent "link target for fixture cleanup")
        ) ;let
      ) ;unless
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)
