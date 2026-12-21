;; view-args-file
;; 读取参数向量的 file 字段（单个文件路径字符串）。
;;
;; 语法
;; ----
;; (view-args-file a)
;;
;; 参数
;; ----
;; a : view-args? 结果向量
;;
;; 返回值
;; ----
;; 文件路径字符串，或 #f（非文件参数时）。

(import (scheme base) (liii check) (gfcode view reader))
(check-set-mode! 'report-failed)

(check (view-args-file (parse-view-args '("README.md"))) => "README.md")
(check (view-args-file (parse-view-args '("src/main.py"))) => "src/main.py")
(check-false (view-args-file (parse-view-args '("--ref" "main"))))
(check-false (view-args-file (parse-view-args '("--help"))))
(check-false (view-args-file (parse-view-args '("a" "b"))))

(check-report)
