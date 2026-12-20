;; git-toplevel
;; 返回包含 cwd（或 :cwd）的仓库根目录绝对路径，不在 Git 工作区时为 #f。
;;
;; 语法
;; ----
;; (git-toplevel [:cwd directory])
;;
;; 参数
;; ----
;; directory：可选的工作目录字符串，默认使用当前目录。
;;
;; 返回值
;; ----
;; 成功返回根目录字符串（已去除尾随空白），不在工作区时返回 #f。

(import (scheme base)
  (liii check)
  (liii path)
  (liii tempfile)
  (liii subprocess run)
  (gfcode view git)
) ;import
(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (dir)
    (define (git . args)
      (check (run (cons "git" args) :cwd dir :stdin 'null :stdout 'discard) => 0)
    ) ;define
    (check (git-toplevel :cwd dir) => #f)
    (git "init" "-b" "main")
    (git "config" "user.name" "T")
    (git "config" "user.email" "t@e.org")
    (git "config" "commit.gpgSign" "false")
    (let ((top (git-toplevel :cwd dir)))
      (check-true (string? top))
      (check (path->string (path-resolve top)) => (path->string (path-resolve dir)))
    ) ;let
    (let ((sub (path->string (path-join dir "sub"))))
      (check (run (list "git" "init" "-b" "main" sub) :stdin 'null :stdout 'discard)
        =>
        0
      ) ;check
      (let ((top (git-toplevel :cwd sub)))
        (check-true (string? top))
        (check (path->string (path-resolve top)) => (path->string (path-resolve sub)))
      ) ;let
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
