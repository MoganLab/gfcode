;; sh-pipe 失败不短路
;; 验证管道中途命令失败时，其 stdout 仍流向下游、退出码取首个失败码。
;;
;; 语法
;; ----
;; (sh-stem-eval '(sh-pipe ...))
;;
;; 参数
;; ----
;; 见 sh-stem-eval-test.scm。
;;
;; 返回值
;; -----
;; integer? 管道退出码：中途命令失败不短路，取首个失败码（pipefail 语义）；
;; 失败级 stdout 仍流向下游，使 head 等下游能照常截断显示。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii tempfile)
  (liii gfsh eval)
) ;import

(check-set-mode! 'report-failed)

;; 回归：失败级 stdout 不被丢弃，照常喂给下游。上游 exit 3 但有 stdout，
;; 下游透传，末端文件应含上游输出；退出码取首个失败码（3）。
(with-temp-file
  (lambda (out)
    (check
      (sh-stem-eval (list 'sh-out
                      out
                      '(sh-pipe (python3 "-c"
                                  "import sys; sys.stdout.write('survived' + chr(10)); sys.exit(3)")
                         (python3 "-c"
                           "import sys; sys.stdout.write(sys.stdin.read())"))
                    ) ;list
      ) ;sh-stem-eval
      =>
      3
    ) ;check
    (check (call-with-input-file out (lambda (p) (read-line p))) => "survived")
  ) ;lambda
  "gfsh-pipe-fail-"
  ".txt"
) ;with-temp-file

;; 退出码非 0 → sh-or 执行第二分支，验证"最终失败"语义成立。
(check
  (sh-stem-eval '(sh-or (sh-pipe (python3 "-c"
                                   "import sys; sys.stdout.write('L1' + chr(10)); sys.exit(8)")
                          (python3 "-c"
                            "import sys; sys.stdout.write(sys.stdin.read())"))
                   (echo "FALLBACK-AFTER-FAILED-PIPE"))
  ) ;sh-stem-eval
  =>
  0
) ;check

(check-report)
