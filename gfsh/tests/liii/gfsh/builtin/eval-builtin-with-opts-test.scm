;; eval-builtin-with-opts
;; 按 opts 中的 :stdout 重定向执行内建命令 thunk。
;;
;; 语法
;; ----
;; (eval-builtin-with-opts thunk opts)
;;
;; 参数
;; ----
;; thunk : procedure?
;; 内建命令求值体（零参）。
;; opts : list?
;; 关键字选项 plist，支持 :stdout 文件路径/'discard 与 :stdout-mode 'append。
;;
;; 返回值
;; -----
;; integer?
;; thunk 的退出码；不支持的目标返回 1。

(import (scheme base)
  (scheme write)
  (scheme file)
  (liii check)
  (liii tempfile)
  (liii gfsh builtin)
) ;import

(check-set-mode! 'report-failed)

;; 无重定向：thunk 输出直通当前输出流
(check
  (with-output-to-string
    (lambda () (eval-builtin-with-opts (lambda () (display "direct") 0) '()))
  ) ;with-output-to-string
  =>
  "direct"
) ;check

;; 'discard：输出被丢弃
(check
  (with-output-to-string
    (lambda ()
      (eval-builtin-with-opts (lambda () (display "gone") 0) (list :stdout 'discard))
    ) ;lambda
  ) ;with-output-to-string
  =>
  ""
) ;check

;; 文件目标：覆盖写入；追加模式：保留旧内容
(with-temp-file
  (lambda (f)
    (check (eval-builtin-with-opts (lambda () (display "one") 0) (list :stdout f))
      =>
      0
    ) ;check
    (check (call-with-input-file f (lambda (p) (read-line p))) => "one")
    (eval-builtin-with-opts (lambda () (display "two") 0)
      (list :stdout f :stdout-mode 'append)
    ) ;eval-builtin-with-opts
    (check (call-with-input-file f (lambda (p) (read-line p))) => "onetwo")
  ) ;lambda
  "gfsh-builtin-opts-"
  ".txt"
) ;with-temp-file

(check-report)
