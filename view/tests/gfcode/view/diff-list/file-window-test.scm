;; file-window
;; 计算文件列表可见窗口的起止索引，最多显示 maxn 行，尽量让选中行居中。
;;
;; 语法
;; ----
;; (file-window selected total maxn)
;;
;; 参数
;; ----
;; selected：当前选中文件索引（从 0 开始）。
;; total：文件总数。
;; maxn：窗口最多显示的行数。
;;
;; 返回值
;; ----
;; 两个值：起始索引和结束索引（均不超过 total，窗口大小不超过 maxn）。

(import (scheme base) (liii check) (gfcode view diff-list))
(check-set-mode! 'report-failed)

(let-values (((start end) (file-window 0 3 5)))
  (check start => 0)
  (check end => 3)
) ;let-values

(let-values (((start end) (file-window 5 8 5)))
  (check start => 3)
  (check end => 8)
) ;let-values

(let-values (((start end) (file-window 2 8 5)))
  (check (- end start) => 5)
) ;let-values

(let-values (((start end) (file-window 0 1 5)))
  (check start => 0)
  (check end => 1)
) ;let-values

(let-values (((start end) (file-window 0 0 5)))
  (check start => 0)
  (check end => 0)
) ;let-values

(check-report)
