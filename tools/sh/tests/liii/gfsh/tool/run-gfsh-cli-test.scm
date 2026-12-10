;; run-gfsh-cli
;; 执行 gf sh 命令行参数分派。
;;
;; 语法
;; ----
;; (run-gfsh-cli args)
;;
;; 参数
;; ----
;; args : list?
;; 命令行参数字符串列表。
;;
;; 返回值
;; -----
;; integer?
;; 执行退出码。

(import (scheme base) (scheme file) (liii check) (liii gfsh tool))

(check-set-mode! 'report-failed)

(define (find-resource path)
  (let ((p1 path) (p2 (string-append "../" path)) (p3 (string-append "../../" path)))
    (cond ((file-exists? p1) p1)
          ((file-exists? p2) p2)
          ((file-exists? p3) p3)
          (else p1)
    ) ;cond
  ) ;let
) ;define

;; 帮助与空参数
(check (run-gfsh-cli '()) => 0)
(check (run-gfsh-cli '("-h")) => 0)
(check (run-gfsh-cli '("--help")) => 0)

;; -c 执行命令
(check (run-gfsh-cli '("-c" "echo cli_test")) => 0)
(check (run-gfsh-cli '("-c" "true")) => 0)

;; 执行脚本文件
(check (run-gfsh-cli (list (find-resource "bash/tests/resources/4_1_echo.sh.stem")))
  =>
  0
) ;check

;; 执行 .bash 文件：先读取转换为 sh-stem，再执行
(check (run-gfsh-cli (list (find-resource "bash/tests/resources/4_1_echo.bash")))
  =>
  0
) ;check

;; --convert 转换测试
(check (run-gfsh-cli (list "--convert" (find-resource "bash/tests/resources/4_1_echo.bash"))
       ) ;run-gfsh-cli
  =>
  0
) ;check
(check (run-gfsh-cli (list "--convert" (find-resource "bash/tests/resources/4_1_echo.sh.stem"))
       ) ;run-gfsh-cli
  =>
  0
) ;check

;; PATH 中即使已有系统 rm，也应优先命中内建；不向外部 rm 传入任何路径。
(check
  (with-output-to-string (lambda () (run-gfsh-cli '("-c" "type -t rm"))))
  =>
  "builtin\n"
) ;check
(check (run-gfsh-cli '("-c" "rm -f")) => 0)
;; 前缀赋值管道仍拒绝空操作数，不触及任何文件。
(check (run-gfsh-cli '("-c" "X=1 rm -- '' | cat")) => 1)

;; 内联 bash 子 shell 文本：不是合法 S-exp，read 失败应回退 bash 解析而非崩溃
(check (run-gfsh-cli '("( echo \"A\"; echo \"B\" )")) => 0)
;; 内联 stem 节点仍正常执行
(check (run-gfsh-cli '("(true)")) => 0)
;; 多词内联 bash：全部参数合并解析，不得静默丢弃首参数之外的词
(check (run-gfsh-cli '("true" "&&" "true")) => 0)
(check (run-gfsh-cli '("false" "&&" "true")) => 1)

(check-report)
