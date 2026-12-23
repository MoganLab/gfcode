;; sh-stem-eval-file
;; 读取并执行 .sh.stem 脚本文件。
;;
;; 语法
;; ----
;; (sh-stem-eval-file filename)
;;
;; 参数
;; ----
;; filename : string?
;; 脚本文件路径。
;;
;; 返回值
;; -----
;; integer?
;; 脚本执行退出码。

(import (scheme base) (liii check) (liii tempfile) (liii gfsh eval))

(check-set-mode! 'report-failed)

(define (find-resource path)
  (let ((p1 path) (p2 (string-append "../" path)))
    (if (file-exists? p1) p1 p2)
  ) ;let
) ;define

;; 执行已有资源文件
(check (sh-stem-eval-file (find-resource "bash/tests/resources/4_1_echo.sh.stem"))
  =>
  0
) ;check
(check (sh-stem-eval-file (find-resource "bash/tests/resources/4_2_sh_if.sh.stem"))
  =>
  0
) ;check

;; 多顶层节点脚本：全部按序执行，不得只读第一个静默丢弃其余
(with-temp-file
  (lambda (script)
    (call-with-output-file script
      (lambda (p) (display "(true)\n(false)\n(true)" p))
    ) ;call-with-output-file
    (check (sh-stem-eval-file script) => 0)
    (call-with-output-file script (lambda (p) (display "(true)\n(false)" p)))
    (check (sh-stem-eval-file script) => 1)
  ) ;lambda
  "gfsh-multi-nodes-"
  ".sh.stem"
) ;with-temp-file

(check-report)
