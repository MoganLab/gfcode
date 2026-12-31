;; restore-literal-all
;; 将词文本中的全部转义哨兵还原为对应字面字符，供 here-string 使用。
;;
;; 语法
;; ----
;; (restore-literal-all str)
;;
;; 参数
;; ----
;; str : string?
;; 可能含 U+0001..U+0006 哨兵的文本。
;;
;; 返回值
;; ------
;; string?
;; 依次还原为 $ ~ * ? [ ]；无哨兵的普通文本保持不变。

(import (scheme base) (liii check) (liii gfsh escape))
(check-set-mode! 'report-failed)

(check (restore-literal-all "plain") => "plain")
(check (restore-literal-all "") => "")
(check (restore-literal-all (string-append escaped-dollar escaped-tilde))
  =>
  "$~"
) ;check
(check (restore-literal-all (string #\x0003 #\x0004 #\x0005 #\x0006)) => "*?[]")
(check (restore-literal-all (string-append "a" (string #\x0003) "b")) => "a*b")

(check-report)
