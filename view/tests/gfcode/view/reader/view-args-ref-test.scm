;; view-args-ref
;; 读取参数向量的 ref 字段（--ref 的 Git 引用字符串）。
;;
;; 语法
;; ----
;; (view-args-ref a)
;;
;; 参数
;; ----
;; a : view-args? 结果向量
;;
;; 返回值
;; ----
;; Git 引用字符串，或 #f（非 --ref 参数时）。

(import (scheme base) (liii check) (gfcode view reader))
(check-set-mode! 'report-failed)

(check (view-args-ref (parse-view-args '("--ref" "main"))) => "main")
(check (view-args-ref (parse-view-args '("--ref" "HEAD"))) => "HEAD")
(check-false (view-args-ref (parse-view-args '("file"))))
(check-false (view-args-ref (parse-view-args '("--ref"))))
(check-false (view-args-ref (parse-view-args '("--help"))))

(check-report)
