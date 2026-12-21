;; view-args?
;; 判定对象是否为 parse-view-args 的结果向量（长度 4）。
;;
;; 语法
;; ----
;; (view-args? obj)
;;
;; 参数
;; ----
;; obj : any
;;
;; 返回值
;; ----
;; #t 当 obj 为长度 4 的向量，否则 #f。

(import (scheme base) (liii check) (gfcode view reader))
(check-set-mode! 'report-failed)

(check-true (view-args? (parse-view-args '("--help"))))
(check-true (view-args? (parse-view-args '("file"))))
(check-true (view-args? (parse-view-args '("--ref" "main"))))
(check-false (view-args? #f))
(check-false (view-args? '()))
(check-false (view-args? (vector 1 2 3)))
(check-false (view-args? (vector 1 2 3 4 5)))

(check-report)
