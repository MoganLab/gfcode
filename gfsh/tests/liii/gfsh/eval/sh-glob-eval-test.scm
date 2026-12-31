;; sh-stem-eval
;; 含活动 glob 模式的命令在执行前被全树预检拦截：sh-stem-eval 遇到
;; sh-glob 节点立即抛 value-error，提示 gfsh 不支持 pathname expansion，
;; 不得在任何命令产生副作用后才报错。
;;
;; 语法
;; ----
;; (sh-stem-eval stem)
;;
;; 参数
;; ----
;; stem : pair?
;; 含 sh-glob 节点的 sh-stem AST。
;;
;; 返回值
;; -----
;; 不返回：抛 'value-error，消息提示 gfsh 不支持 globbing，建议引号或转义。

(import (scheme base)
  (scheme read)
  (liii check)
  (liii gfsh eval)
  (liii gfsh glob)
  (liii gfsh parser)
) ;import
(check-set-mode! 'report-failed)

;; 直接构造的 sh-glob 节点在执行前被拒绝
(check-catch 'value-error (sh-stem-eval '(echo (sh-glob "*.log"))))
(check-catch 'value-error (sh-stem-eval '(rm (sh-glob "a*.txt"))))
(check-catch 'value-error (sh-stem-eval '(cat (sh-glob "[abc].scm"))))

;; sh-glob 作为命令头同样被拒绝
(check-catch 'value-error (sh-stem-eval '((sh-glob "ls") "-l")))
(for-each
  (lambda (text)
    (let* ((ast (bash->sh-stem text))
           (msg #f)
           (out
             (with-output-to-string
               (lambda ()
                 (guard
                   (e
                    (#t (set! msg (if (error-object? e) (error-object-message e) e)))
                   ) ;e
                   (sh-stem-eval ast)
                 ) ;guard
               ) ;lambda
             ) ;with-output-to-string
           ) ;out
          ) ;
      (check out => "")
      (check msg
        =>
        "gfsh: pathname expansion (globbing) is not supported; quote or escape the pattern to pass it literally"
      ) ;check
    ) ;let*
  ) ;lambda
  '("echo before; *.sh" "echo before; $DIR/*.sh arg")
) ;for-each

;; sh-glob 在 sh-concat 拼接片段中被拒绝
(check-catch 'value-error
  (sh-stem-eval '(echo (sh-concat "pre" (sh-glob "*.log"))))
) ;check-catch

;; 动态展开与活动 glob 相邻的混合词同样在执行前被拒绝
(check-catch 'value-error (sh-stem-eval (bash->sh-stem "echo $DIR/*.log")))
(check-catch 'value-error
  (sh-stem-eval (bash->sh-stem "echo pre$(printf x)*.log"))
) ;check-catch
(check-catch 'value-error (sh-stem-eval (bash->sh-stem "echo [$x]")))
(check-catch 'value-error (sh-stem-eval (bash->sh-stem "echo [$(printf x)]")))

(for-each
  (lambda (text) (check-catch 'value-error (sh-stem-eval (bash->sh-stem text))))
  '("echo [a\\*]" "echo [\\]]" "echo [a\"?\"]")
) ;for-each

;; sh-glob 在重定向目标中被拒绝
(check-catch 'value-error
  (sh-stem-eval '(sh-out (sh-glob "*.out") (echo "hi")))
) ;check-catch
(check-catch 'value-error (sh-stem-eval '(sh-in (sh-glob "*.in") (cat))))

;; sh-glob 在 for 循环列表中被拒绝
(check-catch 'value-error
  (sh-stem-eval '(sh-for "f" (sh-list (sh-glob "*.scm")) (echo (sh-ref "f"))))
) ;check-catch

;; sh-glob 在命令组合（sh-and/sh-seq/sh-pipe）成员中被拒绝
(check-catch 'value-error
  (sh-stem-eval '(sh-and (echo "a") (rm (sh-glob "*.tmp"))))
) ;check-catch
(check-catch 'value-error
  (sh-stem-eval '(sh-pipe (cat (sh-glob "*.log")) (grep "x")))
) ;check-catch

;; 报错消息明确告知用户 gfsh 不支持 globbing
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (sh-stem-eval '(echo (sh-glob "*.log")))
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg
    =>
    "gfsh: pathname expansion (globbing) is not supported; quote or escape the pattern to pass it literally"
  ) ;check
) ;let

;; 拒绝发生在任何命令执行之前：序列中前序命令不应产生副作用
;; （以 echo 输出可观察：若先执行 echo 再报错，输出会泄漏到端口）
(let ((out
        (with-output-to-string
          (lambda ()
            (guard (e (#t #f))
              (sh-stem-eval '(sh-seq (echo "should-not-run")
                               (rm (sh-glob "*.tmp"))))
            ) ;guard
          ) ;lambda
        ) ;with-output-to-string
      ) ;out
     ) ;
  (check out => "")
) ;let

;; 未引号 heredoc 的命令替换也在任何前序命令执行前完成全树预检
(let ((out
        (with-output-to-string
          (lambda ()
            (guard (e (#t #f))
              (sh-stem-eval (bash->sh-stem "echo should-not-run\ncat <<EOF\n$(echo *.log)\nEOF")
              ) ;sh-stem-eval
            ) ;guard
          ) ;lambda
        ) ;with-output-to-string
      ) ;out
     ) ;
  (check out => "")
) ;let

;; 赋值命令替换中的 glob 也须在前序命令执行前拒绝
(let ((out
        (with-output-to-string
          (lambda ()
            (guard (e (#t #f))
              (sh-stem-eval (bash->sh-stem "echo should-not-run\nX=$(echo *.log)"))
            ) ;guard
          ) ;lambda
        ) ;with-output-to-string
      ) ;out
     ) ;
  (check out => "")
) ;let

;; 引号保护的字面通配符（普通字符串，非 sh-glob）正常执行，不被拒绝
(check (sh-stem-eval '(echo "*.log")) => 0)
(check (sh-stem-eval '(echo "[Yy]")) => 0)

(check-report)
