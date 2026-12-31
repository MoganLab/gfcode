;; restore-literal
;; 词文本中的转义哨兵还原为字面字符。
;;
;; 语法
;; ----
;; (restore-literal str)
;;
;; 参数
;; ----
;; str : string?
;; 可能含哨兵 U+0001/U+0002 的词文本片段。
;;
;; 返回值
;; -----
;; string?
;; U+0001 → $、U+0002 → ~；glob 哨兵由 restore-literal-all 恢复，
;; 本函数保留其来源供 parser 判断活动 glob。

(import (scheme base) (liii check) (liii gfsh escape))

(check-set-mode! 'report-failed)

(check (restore-literal "plain") => "plain")
(check (restore-literal "") => "")
(check (restore-literal (string-append "a" escaped-dollar "b")) => "a$b")
(check (restore-literal escaped-tilde) => "~")
(check (restore-literal (string-append escaped-dollar "(echo hi)"))
  =>
  "$(echo hi)"
) ;check
(check (restore-literal (string-append escaped-dollar "{TMP}")) => "${TMP}")

(check-report)
