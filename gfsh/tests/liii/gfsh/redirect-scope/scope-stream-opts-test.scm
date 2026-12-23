;; scope-stream-opts
;; 子进程派生前按作用域调整流选项，并登记本次实际落盘的目标。
;;
;; 语法
;; ----
;; (scope-stream-opts opts)
;;
;; 参数
;; ----
;; opts : list?
;; opts plist。
;;
;; 返回值
;; -----
;; list?
;; 调整后的 opts plist：当前作用域已落盘的文件目标改追加模式
;; （:stdout-mode / :stderr-mode → append），其余原样透传。

(import (scheme base)
  (liii check)
  (liii path)
  (liii tempfile)
  (liii gfsh opts)
  (liii gfsh redirect-scope)
  (liii gfsh redirect-entry)
) ;import

(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (dir)
    (let ((x-f (path->string (path-join dir "x.txt")))
          (done-f (path->string (path-join dir "done.txt")))
         ) ;
      ;; 无落盘目标：原样透传
      (call-with-redirect-frame (list (make-redirect-entry x-f #f))
        (lambda ()
          (check (scope-stream-opts (list :stdout x-f :stdout-mode 'truncate))
            =>
            (list :stdout x-f :stdout-mode 'truncate)
          ) ;check
        ) ;lambda
      ) ;call-with-redirect-frame

      ;; 已落盘的目标改追加模式（在原 :stdout-mode 前插入 append，原项保留；
      ;; opts-ref 取首个，故 :stdout-mode 实际取 append）
      (call-with-redirect-frame (list (make-redirect-entry done-f #t))
        (lambda ()
          (check (opts-ref (scope-stream-opts (list :stdout done-f :stdout-mode 'truncate))
                   :stdout-mode
                 ) ;opts-ref
            =>
            'append
          ) ;check
        ) ;lambda
      ) ;call-with-redirect-frame
    ) ;let
  ) ;lambda
) ;with-temp-dir

;; 参数个数错误
(check-catch 'wrong-number-of-args (scope-stream-opts))
(check-catch 'wrong-number-of-args (scope-stream-opts '() #f))

(check-report)
