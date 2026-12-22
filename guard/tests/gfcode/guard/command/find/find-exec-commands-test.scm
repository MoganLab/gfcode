;; find-exec-commands
;; 从 parse-find 的执行动作提取内嵌命令描述，并安全替换 {} 占位符。
;;
;; 语法
;; ----
;; (find-exec-commands parsed placeholder)
;;
;; 参数
;; ----
;; parsed : list?
;; parse-find 返回的关联列表。
;;
;; resolve-start : procedure?
;; 接收 starts 列表，返回用于替换 {} 的路径字符串或 #f（无法确定时）。
;;
;; 返回值
;; ----
;; list?
;; 每项为 ((command . cmd) (args . args) (dir-action? . bool)) 关联列表；
;; 非链接安全模式（-L/-H）下 {} 参数解析为 #f；拒绝动态命令名和 shell 二次解释。

(import (scheme base) (liii check) (gfcode guard command find))
(check-set-mode! 'report-failed)



(define (field item key)
  (cdr (assq key item))
) ;define

(let ((cmds (find-exec-commands (parse-find '("src" "-exec" "rm" "-rf" "{}" "+")) "src")
      ) ;cmds
     ) ;
  (check (length cmds) => 1)
  (check (field (car cmds) 'command) => "rm")
  (check (field (car cmds) 'args) => '("-rf" "src"))
  (check (field (car cmds) 'dir-action?) => #f)
) ;let

(let ((cmds (find-exec-commands (parse-find '("src" "-execdir" "rm" "{}" ";")) "src"))
     ) ;
  (check (field (car cmds) 'dir-action?) => #t)
  (check (field (car cmds) 'args) => '("src"))
) ;let

;; 多起点无法确定 {} 实际属于哪个起点，标为 #f。
(check
  (field
    (car (find-exec-commands (parse-find '("a" "b" "-exec" "rm" "{}" "+")) #f))
    'args
  ) ;field
  =>
  '(#f)
) ;check

;; placeholder 为 #f（多起点或非 -P 链接模式由 walker 传入 #f）时 {} 不可定界。
(check
  (field
    (car (find-exec-commands (parse-find '("src" "-exec" "rm" "{}" "+")) #f))
    'args
  ) ;field
  =>
  '(#f)
) ;check

;; 无 {} 的固定命令原样保留；嵌入其他字符的混合 {} 保守替换为 #f。
(check
  (field
    (car (find-exec-commands (parse-find '("src" "-exec" "echo" "hi" ";")) "src"))
    'args
  ) ;field
  =>
  '("hi")
) ;check
(check
  (field
    (car (find-exec-commands (parse-find '("src" "-exec" "echo" "pre{}" ";")) "src")
    ) ;car
    'args
  ) ;field
  =>
  '(#f)
) ;check

;; 动态内嵌命令名和 shell -c 二次解释均分析失败。
(check-catch 'sh-guard-analysis-error
  (find-exec-commands (parse-find '("src" "-exec" #f ";")) "src")
) ;check-catch
(check-catch 'sh-guard-analysis-error
  (find-exec-commands (parse-find '("src" "-exec" "sh" "-c" "rm x" ";")) "src")
) ;check-catch
(check-catch 'sh-guard-analysis-error
  (find-exec-commands (parse-find '("src" "-execdir" "/bin/bash" "-c" "x" ";"))
    "src"
  ) ;find-exec-commands
) ;check-catch

(check-report)
