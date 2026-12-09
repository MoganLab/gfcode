;; redirect-scope-targets
;; 从 opts plist 收集本层重定向引入的文件目标及是否覆盖写。
;;
;; 语法
;; ----
;; (redirect-scope-targets opts)
;;
;; 参数
;; ----
;; opts : list?
;; opts plist。
;;
;; 返回值
;; -----
;; list? of redirect-entry?
;; 每个条目登记一个文件目标（string）及是否覆盖写（> / 2> 为 #t，
;; >> 为 #f），顺序与 opts 一致。符号目标不进帧。

(import (scheme base)
  (liii check)
  (liii gfsh redirect-scope)
  (liii gfsh redirect-entry)
) ;import

(check-set-mode! 'report-failed)

;; 覆盖写目标（> / 2>）标记为 #t（已落盘）
(let ((ts (redirect-scope-targets '(:stdout "f" :stdout-mode truncate))))
  (check-true (pair? ts))
  (check (redirect-entry-target (car ts)) => "f")
  (check-true (redirect-entry-written? (car ts)))
) ;let

;; 追加写目标（>>）标记为 #f
(let ((ts (redirect-scope-targets '(:stdout "f" :stdout-mode append))))
  (check-true (pair? ts))
  (check (redirect-entry-target (car ts)) => "f")
  (check-false (redirect-entry-written? (car ts)))
) ;let

;; 符号目标（'discard 等）不进帧
(check (redirect-scope-targets '(:stdout discard)) => '())

;; 多个流目标按顺序收集
(let ((ts (redirect-scope-targets '(:stdout "o"
                                     :stdout-mode truncate
                                     :stderr      "e"
                                     :stderr-mode truncate)
          ) ;redirect-scope-targets
      ) ;ts
     ) ;
  (check (length ts) => 2)
  (check (redirect-entry-target (car ts)) => "o")
  (check (redirect-entry-target (cadr ts)) => "e")
) ;let

;; 空 opts 返回空
(check (redirect-scope-targets '()) => '())

;; 参数个数错误
(check-catch 'wrong-number-of-args (redirect-scope-targets))
(check-catch 'wrong-number-of-args (redirect-scope-targets '() #f))

(check-report)
