;; run-view-cli
;; 只读查看单个 Markdown 文件或 Git 差异，不启动 Agent，也不修改源文件。
;;
;; 语法
;; ----
;; (run-view-cli args [terminal])
;;
;; 参数
;; ----
;; args：不含 gf view 前缀的字符串列表，支持 -h、--help、--ref <ref> 或单个 .md 文件。
;; terminal：可选终端，传入时全屏交互；省略或 #f 时直接输出清理后的原文。
;;
;; 返回值
;; ----
;; 帮助与正常阅读退出返回 0；没有差异时打印 No diff.，不进入阅读器并返回 0。
;; 文件不可读或 Git 执行失败返回 1；参数错误返回 2。
;; 交互模式下 q、Esc、Ctrl+C 或 Enter 关闭阅读器并恢复终端。

(import (scheme base)
  (liii check)
  (only (liii os) getcwd chdir)
  (liii path)
  (liii subprocess run)
  (liii string)
  (liii tempfile)
  (liii tui terminal)
  (gfcode view cli)
  (gfcode view theme)
) ;import
(check-set-mode! 'report-failed)

(define* (check-failure args expected message (term #f))
  (let ((err (open-output-string)) (orig *stderr*))
    (dynamic-wind (lambda () (set! *stderr* err))
      (lambda () (check (run-view-cli args term) => expected))
      (lambda () (set! *stderr* orig))
    ) ;dynamic-wind
    (check-true (string-contains? (get-output-string err) message))
  ) ;let
) ;define*

(for-each
  (lambda (flag)
    (let ((status #f))
      (let ((out
              (with-output-to-string
                (lambda () (set! status (run-view-cli (list flag))))
              ) ;with-output-to-string
            ) ;out
           ) ;
        (check status => 0)
        (check-true (string-contains? out "gf view <file.md>"))
        (check-true (string-contains? out "gf view --ref <ref>"))
        (check-true (string-contains? out "No diff."))
        (check-true (string-contains? out "Space or PageDown (PgDn): page down"))
        (check-true (string-contains? out "PageUp (PgUp): page up"))
      ) ;let
    ) ;let
  ) ;lambda
  '("--help" "-h")
) ;for-each
(check-failure '() 2 "Usage:")
(check-failure '("a.md" "b.md") 2 "Usage:")
(check-failure '("a.md.txt") 2 ".md")
(for-each (lambda (args) (check-failure args 2 "--ref"))
  '(("--ref")
    ("--ref" "")
    ("--ref" "  ")
    ("--ref" "--stat")
    ("--ref" "main" "a.md"))
) ;for-each

(with-temp-dir
  (lambda (dir)
    (let* ((file (path->string (path-join dir "example file.MD")))
           (args (list file))
           (source "# 标题\n\n\x1b;[2Jfirst\nsecond\nthird\nfourth\nlast\n")
          ) ;
      (check-failure args 1 "example file.MD")
      (path-write-text file source)
      (let ((status #f))
        (check
          (with-output-to-string (lambda () (set! status (run-view-cli args))))
          =>
          "# 标题\n\nfirst\nsecond\nthird\nfourth\nlast\n"
        ) ;check
        (check status => 0)
      ) ;let
      (for-each
        (lambda (key)
          (let ((term (make-virtual-terminal 80 6)))
            (virtual-terminal-push-key! term 'page-down)
            (virtual-terminal-push-key! term key)
            (virtual-terminal-push-key! term 'escape)
            (check (run-view-cli args term) => 0)
            (check (terminal-poll-key term) => 'escape)
            (check-true (terminal-cursor-visible? term))
            (let ((output (string-join (virtual-terminal-raw term) "")))
              (check-true (string-contains? output "example file.MD"))
              (check-true (string-contains? output "last"))
              (check-true (string-contains? output "\x1b;[?1049h"))
              (check-true (string-contains? output "\x1b;[?1049l"))
            ) ;let
          ) ;let
        ) ;lambda
        '("q" escape ctrl-c enter)
      ) ;for-each
      (check (path-read-text file) => source)
      (path-write-text file "")
      (let ((term (make-virtual-terminal 20 5)))
        (virtual-terminal-push-key! term 'escape)
        (check (run-view-cli args term) => 0)
      ) ;let
      (check (path-read-text file) => "")
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(define (check-view-ref)
  (define args '("--ref" "main"))
  (define term (make-virtual-terminal 80 24))
  (define (git . args)
    (check (run (cons "git" args) :stdin 'null :stdout 'discard) => 0)
  ) ;define
  (define (output terminal)
    (let ((status #f))
      (let ((text
              (with-output-to-string (lambda () (set! status (run-view-cli args terminal))))
            ) ;text
           ) ;
        (check status => 0)
        text
      ) ;let
    ) ;let
  ) ;define
  (virtual-terminal-push-key! term 'escape)
  (check-failure args 1 "git diff" term)
  (git "init" "-b" "main")
  (git "config" "core.autocrlf" "false")
  (path-write-text "file.txt" "old\n")
  (git "add" "file.txt")
  (git "-c" "user.name=Test" "-c" "user.email=test@example.org" "commit"
    "--no-gpg-sign" "-m" "base"
  ) ;git
  (check-failure '("--ref" "no-such-ref") 1 "git diff" term)
  (check (output term) => "No diff.\n")
  (check (output #f) => "No diff.\n")
  (check (virtual-terminal-raw term) => '())
  (check (terminal-poll-key term) => 'escape)
  (path-write-text "file.txt" "\x1b;[2Jnew\n")
  (let ((plain (output #f)))
    (check-true (string-starts? plain "diff --git a/file.txt b/file.txt"))
    (check-true (string-contains? plain "-old\n+new\n"))
    (check-false (string-contains? plain "\x1b;"))
  ) ;let
  (virtual-terminal-push-key! term 'page-down)
  (virtual-terminal-push-key! term "q")
  (virtual-terminal-push-key! term 'escape)
  (check (run-view-cli args term) => 0)
  (check (terminal-poll-key term) => 'escape)
  (check-true (terminal-cursor-visible? term))
  (let ((raw (string-join (virtual-terminal-raw term) "")))
    (for-each (lambda (s) (check-true (string-contains? raw s)))
      (list "\x1b;[?1049h" "Git Diff: main" %fg-removed "-old" %fg-added "+new"
        "\x1b;[?1049l"
      ) ;list
    ) ;for-each
  ) ;let
  (check (path-read-text "file.txt") => "\x1b;[2Jnew\n")
  (git "diff" "--cached" "--exit-code")
) ;define

(with-temp-dir
  (lambda (dir)
    (let ((cwd (getcwd)))
      (dynamic-wind (lambda () (chdir dir)) check-view-ref (lambda () (chdir cwd)))
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
