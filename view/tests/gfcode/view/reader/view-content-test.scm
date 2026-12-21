;; view-content
;; 根据解析后的参数加载文件或 Git 差异，返回统一的内容向量。
;;
;; 语法
;; ----
;; (view-content parsed)
;;
;; 参数
;; ----
;; parsed : vector?
;; parse-view-args 返回的参数向量。
;;
;; 返回值
;; ----
;; 长度为 5 的向量 #(status title make-preview text extra-args)。
;; status 为 'help、'error、'no-diff 或 'ok。
;; 'ok 时 title/make-preview/text 可用于构造阅读器；extra-args 为差异的 :toplevel。
;; 'error 时 text 为错误描述。非交互模式下 view-plain-text 输出清理后的原文。

(import (scheme base)
  (liii check)
  (only (liii os) getcwd chdir)
  (liii path)
  (liii subprocess run)
  (liii string)
  (liii tempfile)
  (liii tui terminal)
  (gfcode view reader)
) ;import
(check-set-mode! 'report-failed)

;; 1. 帮助参数返回 'help，无内容
(let* ((parsed (parse-view-args '("--help"))) (content (view-content parsed)))
  (check (vector-ref content 0) => 'help)
) ;let*

;; 2. 参数错误返回 'error，text 为描述
(let* ((parsed (parse-view-args '())) (content (view-content parsed)))
  (check (vector-ref content 0) => 'error)
  (check (vector-ref content 3) => "Usage:")
) ;let*

;; 3. 文件成功加载：status 'ok，标题为文件名，make-preview 为过程
(with-temp-dir
  (lambda (dir)
    (let ((f (path->string (path-join dir "a.md"))))
      (path-write-text f "hello\n")
      (let* ((parsed (parse-view-args (list f))) (content (view-content parsed)))
        (check (vector-ref content 0) => 'ok)
        (check (vector-ref content 1) => "a.md")
        (check-true (procedure? (vector-ref content 2)))
        (check (vector-ref content 3) => "hello\n")
        (check (vector-ref content 4) => '())
      ) ;let*
    ) ;let
  ) ;lambda
) ;with-temp-dir

;; 4. 不存在的文件返回 'error
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "nope.txt")))
           (parsed (parse-view-args (list f)))
           (content (view-content parsed))
          ) ;
      (check (vector-ref content 0) => 'error)
      (check-true (string-contains? (vector-ref content 3) "nope.txt"))
    ) ;let*
  ) ;lambda
) ;with-temp-dir

;; 5. 二进制文件返回 'error
(with-temp-dir
  (lambda (dir)
    (let ((f (path->string (path-join dir "blob.bin"))))
      (path-write-bytes f (bytevector 65 0 66))
      (let* ((parsed (parse-view-args (list f))) (content (view-content parsed)))
        (check (vector-ref content 0) => 'error)
        (check-true (string-contains? (vector-ref content 3) "binary file not supported")
        ) ;check-true
      ) ;let*
    ) ;let
  ) ;lambda
) ;with-temp-dir

;; 6. Git 差异：无差异返回 'no-diff，有差异返回 'ok 且 extra-args 带 :toplevel

(define (check-view-ref)
  (define (git . args)
    (check (run (cons "git" args) :stdin 'null :stdout 'discard) => 0)
  ) ;define
  (let ((parsed (parse-view-args '("--ref" "main"))))
    (git "init" "-b" "main")
    (git "config" "core.autocrlf" "false")
    (path-write-text "file.txt" "old\n")
    (git "add" "file.txt")
    (git "-c" "user.name=Test" "-c" "user.email=test@example.org" "commit"
      "--no-gpg-sign" "-m" "base"
    ) ;git
    ;; 无差异
    (let ((content (view-content parsed)))
      (check (vector-ref content 0) => 'no-diff)
    ) ;let
    ;; 有差异
    (path-write-text "file.txt" "new\n")
    (let ((content (view-content parsed)))
      (check (vector-ref content 0) => 'ok)
      (check (vector-ref content 1) => "Git Diff: main")
      (check-true (string-contains? (vector-ref content 3) "+new\n"))
      (check-true (pair? (vector-ref content 4)))
    ) ;let
  ) ;let
) ;define

(with-temp-dir
  (lambda (dir)
    (let ((cwd (getcwd)))
      (dynamic-wind (lambda () (chdir dir)) check-view-ref (lambda () (chdir cwd)))
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
