;; pi-collect-review-diff
;; 按比较范围收集 Diff Review 所需的 unified diff 与变更文件清单。
;;
;; 语法
;; ----
;; (pi-collect-review-diff :ref ref :staged staged :runner runner :timeout timeout :max-chars n)
;;
;; 参数
;; ----
;; ref : string? 默认 "main"；Git 比较基准。
;; staged : boolean? 默认 #f；为 #t 时只收集已暂存改动。
;; runner : procedure? 可选测试接缝，签名 (command timeout) -> (text is-error?)。
;; timeout : integer? 默认 600。
;; max-chars : integer? 默认 PI_REVIEW_DIFF_MAX_CHARS；diff 字符数低于此值时 inline? 为 #t。
;;
;; 返回值
;; ----
;; alist
;; status 为 'ok、'empty 或 'error。'ok 时含 scope、ref、staged、files、paths、diff、inline?；
;; 'empty 时 diff 为 ""、files 为空；'error 时 message 为可读错误文本、diff 为 #f。
;; 不回退到 HEAD~1，也不裁剪变更文件数量。

(import (scheme base)
  (liii check)
  (liii string)
  (liii path)
  (liii tempfile)
  (liii subprocess run)
  (only (liii subprocess run) %run-values)
  (liii pi code core tools bash)
  (gfcode code-review diff)
) ;import

(check-set-mode! 'report-failed)

;; 用注入的 runner 模拟 git 命令，避免单测依赖真实仓库状态。

(define (make-runner table calls-box)
  (lambda (cmd timeout)
    (vector-set! calls-box 0 (cons cmd (vector-ref calls-box 0)))
    (let ((entry (assoc cmd table)))
      (if entry (values (cadr entry) (caddr entry)) (values "" #t))
    ) ;let
  ) ;lambda
) ;define

(define (make-calls-box)
  (vector '())
) ;define

(define (calls box)
  (reverse (vector-ref box 0))
) ;define

(define diff-cmd
  "git diff --no-color --no-ext-diff --no-textconv --end-of-options main --"
) ;define

(define files-cmd
  "git diff --name-status --no-renames --no-color --no-ext-diff --no-textconv --end-of-options main --"
) ;define

;; 1. 默认 ref=main，有变更，inline
(let* ((box (make-calls-box))
       (runner (make-runner (list (list diff-cmd
                                    "diff --git a/a.scm b/a.scm\n--- a/a.scm\n+++ b/a.scm\n@@ -1 +1 @@\n-old\n+new\n"
                                    #f
                                  ) ;list
                              (list files-cmd "M\ta.scm\n" #f)
                            ) ;list
                 box
               ) ;make-runner
       ) ;runner
       (res (pi-collect-review-diff :runner runner))
      ) ;
  (check (cdr (assoc 'status res)) => 'ok)
  (check (cdr (assoc 'scope res)) => "changes against main")
  (check (cdr (assoc 'ref res)) => "main")
  (check (cdr (assoc 'staged res)) => #f)
  (check (cdr (assoc 'diff res))
    =>
    "diff --git a/a.scm b/a.scm\n--- a/a.scm\n+++ b/a.scm\n@@ -1 +1 @@\n-old\n+new\n"
  ) ;check
  (check (cdr (assoc 'inline? res)) => #t)
  (check (cdr (assoc 'paths res)) => '("a.scm"))
  (check (cdr (assoc 'message res)) => #f)
  (check (calls box) => (list diff-cmd files-cmd))
) ;let*

;; 2. 无变更：status 为 empty，不回退，不再调用 files 命令
(let* ((box (make-calls-box))
       (runner (make-runner (list (list diff-cmd "" #f)) box))
       (res (pi-collect-review-diff :runner runner))
      ) ;
  (check (cdr (assoc 'status res)) => 'empty)
  (check (cdr (assoc 'diff res)) => "")
  (check (cdr (assoc 'files res)) => '())
  (check (length (calls box)) => 1)
) ;let*

;; 3. git diff 失败：status 为 error，message 可读，diff 为 #f
(let* ((box (make-calls-box))
       (runner (make-runner (list (list diff-cmd "fatal: bad rev" #t)) box))
       (res (pi-collect-review-diff :runner runner :ref "main"))
      ) ;
  (check (cdr (assoc 'status res)) => 'error)
  (check-true (string-contains? (cdr (assoc 'message res)) "git diff"))
  (check-true (string-contains? (cdr (assoc 'message res)) "fatal: bad rev"))
  (check (cdr (assoc 'diff res)) => #f)
) ;let*

;; 4. 自定义 ref 命令使用该 ref
(let* ((box (make-calls-box))
       (runner (make-runner (list (list "git diff --no-color --no-ext-diff --no-textconv --end-of-options HEAD~3 --"
                                    "diff --git a/x b/x\n"
                                    #f
                                  ) ;list
                              (list "git diff --name-status --no-renames --no-color --no-ext-diff --no-textconv --end-of-options HEAD~3 --"
                                "M\tx\n"
                                #f
                              ) ;list
                            ) ;list
                 box
               ) ;make-runner
       ) ;runner
       (res (pi-collect-review-diff :runner runner :ref "HEAD~3"))
      ) ;
  (check (cdr (assoc 'status res)) => 'ok)
  (check (cdr (assoc 'scope res)) => "changes against HEAD~3")
  (check (cdr (assoc 'ref res)) => "HEAD~3")
  (check (cdr (assoc 'paths res)) => '("x"))
) ;let*

;; 5. --staged 使用 --cached 命令
(let* ((box (make-calls-box))
       (runner (make-runner (list (list "git diff --no-color --no-ext-diff --no-textconv --cached --end-of-options --"
                                    "diff --git a/s b/s\n"
                                    #f
                                  ) ;list
                              (list "git diff --name-status --no-renames --no-color --no-ext-diff --no-textconv --cached --end-of-options --"
                                "A\ts\n"
                                #f
                              ) ;list
                            ) ;list
                 box
               ) ;make-runner
       ) ;runner
       (res (pi-collect-review-diff :runner runner :staged #t))
      ) ;
  (check (cdr (assoc 'status res)) => 'ok)
  (check (cdr (assoc 'scope res)) => "staged changes")
  (check (cdr (assoc 'staged res)) => #t)
  (check (cdr (assoc 'paths res)) => '("s"))
) ;let*

;; 6. 解析多种状态：modified / added / deleted / renamed
(let* ((files-text "M\ta.scm\nA\tb.scm\nD\tc.scm\nR100\td.scm\told-d.scm\n")
       (box (make-calls-box))
       (runner (make-runner (list (list diff-cmd "diff --git a/a.scm b/a.scm\n" #f)
                              (list files-cmd files-text #f)
                            ) ;list
                 box
               ) ;make-runner
       ) ;runner
       (res (pi-collect-review-diff :runner runner))
       (files (cdr (assoc 'files res)))
      ) ;
  (check (length files) => 4)
  (check (cdr (assoc 'path (list-ref files 0))) => "a.scm")
  (check (cdr (assoc 'status (list-ref files 0))) => "modified")
  (check (cdr (assoc 'status (list-ref files 1))) => "added")
  (check (cdr (assoc 'status (list-ref files 2))) => "deleted")
  (check (cdr (assoc 'status (list-ref files 3))) => "renamed")
  (check (cdr (assoc 'from (list-ref files 3))) => "old-d.scm")
) ;let*

;; 7. 超过 max-chars 时 inline? 为 #f，但 diff 仍完整保留
(let* ((big (string-append "diff --git a/big b/big\n" (make-string 30000 #\x)))
       (box (make-calls-box))
       (runner (make-runner (list (list diff-cmd big #f) (list files-cmd "M\tbig\n" #f)) box)
       ) ;runner
       (res (pi-collect-review-diff :runner runner :max-chars 1000))
      ) ;
  (check (cdr (assoc 'status res)) => 'ok)
  (check (cdr (assoc 'inline? res)) => #f)
  (check (string-length (cdr (assoc 'diff res))) => (string-length big))
  (check (cdr (assoc 'paths res)) => '("big"))
) ;let*

;; 8. 真实临时仓库：默认 main 范围与 --staged 范围正确
(with-temp-dir
  (lambda (dir)
    (define (git . args)
      (check (run (cons "git" args) :cwd dir :stdin 'null :stdout 'discard) => 0)
    ) ;define
    (define (write name text)
      (path-write-text (path->string (path-join dir name)) text)
    ) ;define
    (define (run-in-dir command . rest)
      (let-values (((out err code) (%run-values (string-split command " ") :cwd dir :stdin 'null))
                  ) ;
        (if (zero? code) (values out #f) (values err #t))
      ) ;let-values
    ) ;define
    (git "init" "-b" "main")
    (git "config" "core.autocrlf" "false")
    (git "config" "user.name" "Diff Test")
    (git "config" "user.email" "diff@example.com")
    (git "config" "commit.gpgSign" "false")
    (write "a.scm" "(define a 1)\n")
    (write "b.scm" "(define b 1)\n")
    (git "add" "a.scm" "b.scm")
    (git "commit" "-m" "base")
    (write "a.scm" "(define a 2)\n")
    (let ((res (pi-collect-review-diff :runner run-in-dir)))
      (check (cdr (assoc 'status res)) => 'ok)
      (check (cdr (assoc 'scope res)) => "changes against main")
      (check (cdr (assoc 'paths res)) => '("a.scm"))
      (check-true (string-contains? (cdr (assoc 'diff res)) "+(define a 2)"))
      (check-true (string-contains? (cdr (assoc 'diff res)) "-(define a 1)"))
      (check (cdr (assoc 'inline? res)) => #t)
    ) ;let
    ;; 删除文件：diff 仍包含删除内容，files 含 deleted
    (delete-file (path->string (path-join dir "b.scm")))
    (let ((res (pi-collect-review-diff :runner run-in-dir)))
      (check (cdr (assoc 'status res)) => 'ok)
      (check (member "b.scm" (cdr (assoc 'paths res))) => '("b.scm"))
      (check-true (string-contains? (cdr (assoc 'diff res)) "(define b 1)"))
    ) ;let
    ;; --staged：暂存一个新文件，工作区另改一个未暂存文件
    (write "c.scm" "(define c 1)\n")
    (git "add" "c.scm")
    (write "a.scm" "(define a 3)\n")
    (let ((res (pi-collect-review-diff :runner run-in-dir :staged #t)))
      (check (cdr (assoc 'status res)) => 'ok)
      (check (cdr (assoc 'scope res)) => "staged changes")
      (check (cdr (assoc 'paths res)) => '("c.scm"))
      (check-false (string-contains? (cdr (assoc 'diff res)) "define a"))
    ) ;let
    ;; 相对 main 无变更（提交所有改动后回到干净状态）：返回 empty，不回退
    (git "add" "-A")
    (git "commit" "-m" "all changes")
    (let ((res (pi-collect-review-diff :runner run-in-dir :ref "main")))
      (check (cdr (assoc 'status res)) => 'empty)
      (check (cdr (assoc 'diff res)) => "")
    ) ;let
    ;; 但相对 HEAD~1 仍有变更
    (let ((res (pi-collect-review-diff :runner run-in-dir :ref "HEAD~1")))
      (check (cdr (assoc 'status res)) => 'ok)
    ) ;let
    ;; ref 不存在：返回 error
    (let ((res (pi-collect-review-diff :runner run-in-dir :ref "does-not-exist")))
      (check (cdr (assoc 'status res)) => 'error)
      (check-true (string-contains? (cdr (assoc 'message res)) "git diff"))
    ) ;let
  ) ;lambda
  "gf review diff "
) ;with-temp-dir

(check-report)
