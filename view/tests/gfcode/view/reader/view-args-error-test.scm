;; view-args-error
;; 读取参数向量的 error 字段（参数错误描述）。
;;
;; 语法
;; ----
;; (view-args-error a)
;;
;; 参数
;; ----
;; a : view-args? 结果向量
;;
;; 返回值
;; ----
;; 错误描述字符串，或 #f（参数正确时）。

(import (scheme base) (liii check) (gfcode view reader))
(check-set-mode! 'report-failed)

(check (view-args-error (parse-view-args '())) => "Usage:")
(check (view-args-error (parse-view-args '("a" "b"))) => "Usage:")
(check (view-args-error (parse-view-args '("--ref")))
  =>
  "--ref requires a single Git reference"
) ;check
(check (view-args-error (parse-view-args '("--ref" "main" "extra")))
  =>
  "--ref requires a single Git reference"
) ;check
(check-false (view-args-error (parse-view-args '("--help"))))
(check-false (view-args-error (parse-view-args '("file"))))
(check-false (view-args-error (parse-view-args '("--ref" "main"))))

(check-report)
