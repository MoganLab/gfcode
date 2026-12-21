;; view-plain-text
;; CLI 非交互模式下输出清理终端控制序列后的原文。
;;
;; 语法
;; ----
;; (view-plain-text content)
;;
;; 参数
;; ----
;; content : vector?
;; view-content 返回的 'ok 内容向量。
;;
;; 返回值
;; ----
;; 无返回值；副作用为向当前输出端口写出清理后的文本。

(import (scheme base)
  (liii check)
  (liii path)
  (liii string)
  (liii tempfile)
  (gfcode view reader)
) ;import
(check-set-mode! 'report-failed)

;; 普通文件输出原文，不含 ANSI 控制序列
(with-temp-dir
  (lambda (dir)
    (let ((f (path->string (path-join dir "code.scm"))))
      (path-write-text f "(define x 42)\n")
      (let* ((parsed (parse-view-args (list f)))
             (content (view-content parsed))
             (out (with-output-to-string (lambda () (view-plain-text content))))
            ) ;
        (check out => "(define x 42)\n")
        (check-false (string-contains? out "\x1b;["))
      ) ;let*
    ) ;let
  ) ;lambda
) ;with-temp-dir

;; 包含控制序列的文件被清理后再输出
(with-temp-dir
  (lambda (dir)
    (let ((f (path->string (path-join dir "dirty.txt"))))
      (path-write-text f "\x1b;[2Jhello\nworld\n")
      (let* ((parsed (parse-view-args (list f)))
             (content (view-content parsed))
             (out (with-output-to-string (lambda () (view-plain-text content))))
            ) ;
        (check out => "hello\nworld\n")
        (check-false (string-contains? out "\x1b;"))
      ) ;let*
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
