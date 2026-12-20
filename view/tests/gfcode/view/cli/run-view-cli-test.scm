;; run-view-cli
;; 只读查看单个 Markdown 文件，不启动 Agent，也不修改源文件。
;;
;; 语法
;; ----
;; (run-view-cli args [terminal])
;;
;; 参数
;; ----
;; args：不含 gf view 前缀的字符串列表，支持 -h、--help 或单个 .md 文件，扩展名不区分大小写。
;; terminal：可选终端，传入时全屏交互；省略或 #f 时直接输出清理后的原文。
;;
;; 返回值
;; ----
;; 帮助与正常阅读退出返回 0；文件不可读返回 1；参数个数或文件类型错误返回 2。
;; 交互模式下 q、Esc、Ctrl+C 或 Enter 关闭阅读器并恢复终端。

(import (scheme base)
  (liii check)
  (liii path)
  (liii string)
  (liii tempfile)
  (liii tui terminal)
  (gfcode view cli)
) ;import
(check-set-mode! 'report-failed)

(define (check-failure args expected message)
  (let ((err (open-output-string)) (orig *stderr*))
    (dynamic-wind (lambda () (set! *stderr* err))
      (lambda () (check (run-view-cli args) => expected))
      (lambda () (set! *stderr* orig))
    ) ;dynamic-wind
    (check-true (string-contains? (get-output-string err) message))
  ) ;let
) ;define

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
      ) ;let
    ) ;let
  ) ;lambda
  '("--help" "-h")
) ;for-each
(check-failure '() 2 "Usage:")
(check-failure '("a.md" "b.md") 2 "Usage:")
(check-failure '("a.md.txt") 2 ".md")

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

(check-report)
