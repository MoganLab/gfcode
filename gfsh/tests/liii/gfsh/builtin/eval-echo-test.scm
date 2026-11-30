;; eval-echo
;; 内建 echo：参数以空格连接输出并换行。
;;
;; 语法
;; ----
;; (eval-echo args)
;;
;; 参数
;; ----
;; args : list?
;; 已展开的字符串参数列表。
;;
;; 返回值
;; -----
;; integer?
;; 恒为 0。

(import (scheme base)
  (scheme write)
  (liii check)
  (liii string)
  (liii gfsh builtin)
) ;import

(check-set-mode! 'report-failed)

(check (eval-echo '()) => 0)
(check
  (string-trim-right
    (with-output-to-string (lambda () (eval-echo '("a" "b"))))
    #\newline
  ) ;string-trim-right
  =>
  "a b"
) ;check

;; -n 抑制换行；-e 解释转义；-ne 合并；未知选项当正文
(check
  (with-output-to-string (lambda () (eval-echo '("-n" "hi"))))
  =>
  "hi"
) ;check
(check
  (with-output-to-string (lambda () (eval-echo '("-e" "a\\tb"))))
  =>
  "a\tb\n"
) ;check
(check
  (with-output-to-string (lambda () (eval-echo '("-ne" "x\\n"))))
  =>
  "x\n"
) ;check
(check
  (with-output-to-string (lambda () (eval-echo '("-x" "hi"))))
  =>
  "-x hi\n"
) ;check

(check-report)
