;; pi-truncate-bash-output
;; 保留 bash 输出尾部并附截断说明；滚动缓冲调用方可传入完整输出的总行数。
;;
;; 语法
;; ----
;; (pi-truncate-bash-output text)
;; (pi-truncate-bash-output text total-lines)
;;
;; 参数
;; ----
;; text : string?，待截断的清理后文本。
;; total-lines : integer?，可选，完整输出的总行数；缺省取 text 行数。
;;
;; 返回值
;; ----
;; string?，至多保留 2000 行或 50KiB 尾部并附说明；total-lines 用于
;; 滚动尾窗场景，避免把已丢弃的历史行误算为不存在。

(import (scheme base) (liii check) (liii string) (liii pi code core tools bash))

(check-set-mode! 'report-failed)

(check (pi-truncate-bash-output "ok\n") => "ok\n")
(let* ((text "last-1\nlast-2\nlast-3")
       (formatted (pi-truncate-bash-output text 15000))
      ) ;
  (check-true (string-contains? formatted "Showing lines 14998-15000 of 15000"))
) ;let*

(check-report)
