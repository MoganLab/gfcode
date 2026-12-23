;; builtin-scope-opts
;; 内建命令的流选项调整：未在共享输出端口时按作用域调整并登记 stdout 目标。
;;
;; 语法
;; ----
;; (builtin-scope-opts opts)
;;
;; 参数
;; ----
;; opts : list?
;; opts plist。
;;
;; 返回值
;; -----
;; list?
;; 在共享输出端口生效时原样返回；否则返回按作用域调整后的 opts
;; （已落盘的 stdout 目标改追加模式），并登记 stdout 目标。

(import (scheme base)
  (liii check)
  (liii path)
  (liii tempfile)
  (liii gfsh opts)
  (liii gfsh redirect-scope)
  (liii gfsh redirect-entry)
  (liii gfsh builtin)
) ;import

(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (dir)
    (let ((b-f (path->string (path-join dir "b.txt")))
          (done-f (path->string (path-join dir "done.txt")))
         ) ;
      ;; 无共享端口、无落盘目标：原样透传 stdout 目标
      (call-with-redirect-frame (list (make-redirect-entry b-f #f))
        (lambda ()
          (check (builtin-scope-opts (list :stdout b-f :stdout-mode 'truncate))
            =>
            (list :stdout b-f :stdout-mode 'truncate)
          ) ;check
        ) ;lambda
      ) ;call-with-redirect-frame

      ;; 无共享端口、已落盘目标：stdout 改追加并登记
      ;; （在原 :stdout-mode 前插入 append，opts-ref 取 append）
      (call-with-redirect-frame (list (make-redirect-entry done-f #t))
        (lambda ()
          (check (opts-ref (builtin-scope-opts (list :stdout done-f :stdout-mode 'truncate))
                   :stdout-mode
                 ) ;opts-ref
            =>
            'append
          ) ;check
          (check-true (redirect-target-written? done-f))
        ) ;lambda
      ) ;call-with-redirect-frame
    ) ;let
  ) ;lambda
) ;with-temp-dir

;; 参数个数错误
(check-catch 'wrong-number-of-args (builtin-scope-opts))
(check-catch 'wrong-number-of-args (builtin-scope-opts '() #f))

(check-report)
