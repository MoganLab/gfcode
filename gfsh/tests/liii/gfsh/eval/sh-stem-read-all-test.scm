;; sh-stem-read-all
;; 从端口读取全部顶层 stem 节点。
;;
;; 语法
;; ----
;; (sh-stem-read-all port)
;;
;; 参数
;; ----
;; port : input-port?
;; 输入端口。
;;
;; 返回值
;; -----
;; pair?
;; 单节点原样返回；多节点包成 sh-seq；空输入返回 (noop)。

(import (scheme base) (scheme read) (liii check) (liii gfsh eval))

(check-set-mode! 'report-failed)

(check (sh-stem-read-all (open-input-string "(echo \"ONE\")")) => '(echo "ONE"))
(check (sh-stem-read-all (open-input-string "(echo \"ONE\")\n(echo \"TWO\")"))
  =>
  '(sh-seq (echo "ONE") (echo "TWO"))
) ;check
(check (sh-stem-read-all (open-input-string "")) => '(noop))
(check (sh-stem-read-all (open-input-string "(true)\n(false)\n(true)"))
  =>
  '(sh-seq (true) (false) (true))
) ;check

(check-report)
