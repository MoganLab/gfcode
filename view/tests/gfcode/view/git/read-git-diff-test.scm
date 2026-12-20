;; read-git-diff
;; 读取指定 Git 引用与工作区之间的统一 diff，不启动分页器或外部差异程序。
;;
;; 语法
;; ----
;; (read-git-diff ref [:cwd directory])
;;
;; 参数
;; ----
;; ref：Git 分支、标签或提交等引用字符串，作为单独的参数传给 Git。
;; directory：可选的工作目录字符串，默认使用当前目录。
;;
;; 返回值
;; ----
;; 成功返回两个值：完整 diff 原文和 #f。无差异时原文为 ""，未跟踪文件不计入。
;; Git 执行失败时返回 #f 和清理过的错误信息。调用方负责在显示原文前清理控制序列。

(import (scheme base)
  (liii check)
  (liii path)
  (liii string)
  (liii subprocess run)
  (liii tempfile)
  (gfcode view git)
) ;import
(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (dir)
    (define (git . args)
      (let-values (((out err code) (%run-values (cons "git" args) :cwd dir :stdin 'null)))
        (check code => 0)
        out
      ) ;let-values
    ) ;define
    (define (write-file name text)
      (path-write-text (path->string (path-join dir name)) text)
    ) ;define
    (define (diff ref)
      (let-values (((text err) (read-git-diff ref :cwd dir)))
        (check err => #f)
        text
      ) ;let-values
    ) ;define
    (define (check-error ref)
      (let-values (((text err) (read-git-diff ref :cwd dir)))
        (check text => #f)
        (check-true (string-contains? err "git diff"))
      ) ;let-values
    ) ;define
    (check-error "HEAD")
    (git "init" "-b" "main")
    (git "config" "core.autocrlf" "false")
    (git "config" "user.name" "View Test")
    (git "config" "user.email" "view@example.com")
    (git "config" "commit.gpgSign" "false")
    (git "config" "color.ui" "always")
    (write-file "main" "old\n")
    (git "add" "main")
    (git "commit" "-m" "base")
    (write-file "untracked" "ignored\n")
    (check (diff "main") => "")
    (git "checkout" "-b" "feature")
    (write-file "main" "committed\n")
    (git "commit" "-am" "change")
    (check (diff "HEAD") => "")
    (check-true (string-contains? (diff "main") "-old\n+committed\n"))
    (write-file "staged file.txt" "staged\n")
    (git "add" "staged file.txt")
    (write-file "main" "unstaged\n")
    (let ((text (diff "HEAD~1")))
      (check text => (diff "main"))
      (check-true (string-contains? text "-old\n+unstaged\n"))
      (check-true (string-contains? text "+staged\n"))
      (check-false (string-contains? text "ignored"))
      (check-false (string-contains? text "\x1b;"))
    ) ;let
    (check-error "not-a-ref")
    (check-error "untracked")
    (check-error "--output=unexpected")
    (check-false (path-file? (path-join dir "unexpected")))
  ) ;lambda
  "gf view git "
) ;with-temp-dir

(check-report)
