;; pi-execute-bash（gfsh 模式）
;; 执行 bash 命令时启用 gfsh 的选项支持与错误区分
;;
;; 语法
;; ----
;; (pi-execute-bash args)
;; (pi-execute-bash args :gfsh? boolean?)
;;
;; 参数
;; ----
;; args : list?，工具参数
;; :gfsh? : boolean?，是否以 gfsh 执行；缺省取 current-pi-bash-gfsh
;;
;; 返回值
;; ------
;; record?，工具结果；gfsh 解析/执行/超时错误分别带
;; "gfsh parse error:" / "gfsh execution error:" 前缀

(import (scheme base)
  (liii check)
  (liii pi agent tools)
  (liii pi code core tools)
  (liii pi code core tools bash)
  (liii pi code core tools bash gfsh)
  (liii string)
) ;import

(check-set-mode! 'report-failed)


;; gfsh 模式正常命令执行成功
(let-values (((out is-err) (pi-execute-bash '(("command" . "echo 'gfsh ok'")) :gfsh? #t)))
  (check is-err => #f)
  (check-true (string-contains? out "gfsh ok"))
) ;let-values

;; gfsh 模式语法解析出错：明确标明 gfsh parse error
(let-values (((out is-err) (pi-execute-bash '(("command" . "for")) :gfsh? #t)))
  (check is-err => #t)
  (check-true (string-contains? out "gfsh parse error:"))
  (check-true (string-contains? out "缺少循环变量"))
) ;let-values

;; gfsh 模式函数定义不支持：parse error 且消息明确说明不支持函数定义
(let-values (((out is-err)
              (pi-execute-bash '(("command" . "demo() { echo hi; }")) :gfsh? #t)
             ) ;
            ) ;
  (check is-err => #t)
  (check-true (string-contains? out "gfsh parse error:"))
  (check-true (string-contains? out "function definition is not supported"))
) ;let-values
(let-values (((out is-err)
              (pi-execute-bash '(("command" . "function demo { echo hi; }")) :gfsh? #t)
             ) ;
            ) ;
  (check is-err => #t)
  (check-true (string-contains? out "gfsh parse error:"))
  (check-true (string-contains? out "function definition is not supported"))
) ;let-values

;; gfsh 模式运行出错（非 0 退出码）：明确标明 gfsh execution error
(let-values (((out is-err) (pi-execute-bash '(("command" . "false")) :gfsh? #t)))
  (check is-err => #t)
  (check-true (string-contains? out "gfsh execution error: Command exited with code 1")
  ) ;check-true
) ;let-values

;; gfsh 模式运行时异常：只输出简洁错误，不泄漏 Scheme stack trace
(let-values (((out is-err)
              (pi-execute-bash '(("command"
                                  . "echo \"$GFSH_TEST_UNBOUND_VARIABLE\""))
                :gfsh? #t
              ) ;pi-execute-bash
             ) ;
            ) ;
  (check is-err => #t)
  (check-true (string-contains? out "GFSH_TEST_UNBOUND_VARIABLE: unbound variable")
  ) ;check-true
  (check-false (string-contains? out "Stack trace:"))
) ;let-values

;; gfsh 模式超时出错：明确标明 gfsh execution error
(let-values (((out is-err)
              (pi-execute-bash '(("command" . "echo test"))
                :gfsh?      #t
                :timed-out? #t
                :timeout    3
              ) ;pi-execute-bash
             ) ;
            ) ;
  (check is-err => #t)
  (check-true (string-contains? out "gfsh execution error: Command timed out after 3 seconds")
  ) ;check-true
) ;let-values

;; 支持通过 current-pi-bash-gfsh 动态参数开启 gfsh
(parameterize ((current-pi-bash-gfsh #t))
  (let-values (((out is-err) (pi-execute-bash '(("command" . "echo ((")))))
    (check is-err => #t)
    (check-true (string-contains? out "gfsh parse error:"))
  ) ;let-values
) ;parameterize

;; 显式 :gfsh? #f 覆盖全局开启：不进入 gfsh 模式，命令交给 bash 执行
(parameterize ((current-pi-bash-gfsh #t))
  (let-values (((out is-err)
                (pi-execute-bash '(("command" . "echo 'bash override ok'")) :gfsh? #f)
               ) ;
              ) ;
    (check is-err => #f)
    (check-true (string-contains? out "bash override ok"))
    (check-false (string-contains? out "gfsh"))
  ) ;let-values
) ;parameterize

;; 显式 :gfsh? #f 在超时分支同样覆盖全局开启（不带 gfsh 前缀）
(parameterize ((current-pi-bash-gfsh #t))
  (let-values (((out is-err)
                (pi-execute-bash '(("command" . "echo test"))
                  :gfsh?      #f
                  :timed-out? #t
                  :timeout    3
                ) ;pi-execute-bash
               ) ;
              ) ;
    (check is-err => #t)
    (check-true (string-contains? out "Command timed out after 3 seconds"))
    (check-false (string-contains? out "gfsh execution error:"))
  ) ;let-values
) ;parameterize

;; 经由 execute-tool-call 调用时带 :gfsh? 选项
(let ((res (execute-tool-call "bash" '(("command" . "for")) :gfsh? #t)))
  (check-true (pi-tool-result-is-error res))
  (check-true (string-contains? (pi-extract-tool-result-text res) "gfsh parse error:")
  ) ;check-true
) ;let

(let ((res (execute-tool-call "bash" '(("command" . "false")) :gfsh? #t)))
  (check-true (pi-tool-result-is-error res))
  (check-true (string-contains? (pi-extract-tool-result-text res) "gfsh execution error:")
  ) ;check-true
) ;let

;; 复合词参数边界：引号包裹的 git 格式串不得被拆成独立参数
(let-values (((out is-err)
              (pi-execute-bash (list (cons "command" "printf '<%s>\\n' --pretty=format:'%h %s' END"))
                :gfsh? #t
              ) ;pi-execute-bash
             ) ;
            ) ;
  (check is-err => #f)
  (check-true (string-contains? out "<--pretty=format:%h %s>"))
  (check-true (string-contains? out "<END>"))
) ;let-values

;; 单引号包裹的变量不展开：--a='$X' 传字面量 $X
(let-values (((out is-err)
              (pi-execute-bash (list (cons "command" "printf '<%s>\\n' --a='$X'")) :gfsh? #t)
             ) ;
            ) ;
  (check is-err => #f)
  (check-true (string-contains? out "<--a=$X>"))
) ;let-values

;; 前缀赋值与紧邻引号值不吞后续命令名
(let-values (((out is-err)
              (pi-execute-bash (list (cons "command" "A=x 'printf' '<%s>\\n' ok")) :gfsh? #t)
             ) ;
            ) ;
  (check is-err => #f)
  (check-true (string-contains? out "<ok>"))
) ;let-values

(check-report)
