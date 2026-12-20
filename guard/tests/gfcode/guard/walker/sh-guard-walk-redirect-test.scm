;; sh-guard-walk-redirect
;; 重定向写目标提取、变量赋值与 cd 跟踪的针对性测试。
;;
;; 语法
;; ----
;; (sh-guard-walk ast (cwd "."))
;;
;; 参数
;; ----
;; ast : pair?
;; bash->sh-stem 产生的 sh-stem。
;;
;; cwd : string?
;; 可选工作目录，用于解析相对写目标与 cd 跟踪；缺省 "."。
;;
;; 返回值
;; ----
;; list?
;; 每项的 write-target：#f 表示无写操作，绝对路径字符串表示确定的写目标，
;; 'unknown-write-target 表示无法静态确定。多重重定向的每个写目标独立展开
;; 为一条 invocation。路径按平台分隔符规范化，断言用 basename/父目录比较，
;; 不硬编码 / 或 \。

(import (scheme base)
  (liii check)
  (liii list)
  (liii os)
  (liii path)
  (liii gfsh parser)
  (gfcode guard walker)
) ;import
(check-set-mode! 'report-failed)

(define (field invocation key)
  (cdr (assq key invocation))
) ;define

;; 写目标的 basename。

(define (target-name inv)
  (path-name (path (field inv 'write-target)))
) ;define

;; 写目标父目录的 basename（用于判断落在哪个子目录）。

(define (target-parent-name inv)
  (path-name (path-parent (path (field inv 'write-target))))
) ;define

;; ---- 重定向写目标提取 ----

;; 无重定向：write-target 为 #f（无写操作）。
(let ((calls (sh-guard-walk (bash->sh-stem "echo hi"))))
  (check (length calls) => 1)
  (check (field (car calls) 'write-target) => #f)
) ;let

;; stdout 覆盖写：写目标解析为相对 cwd 的绝对路径。
(let ((calls (sh-guard-walk (bash->sh-stem "echo hi > out.txt") "/ws")))
  (check (length calls) => 1)
  (check (field (car calls) 'command) => "echo")
  (check-true (string? (field (car calls) 'write-target)))
  (check (target-name (car calls)) => "out.txt")
  (check (target-parent-name (car calls)) => "ws")
) ;let

;; stdout 追加写同样产生写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "git log >> notes.txt") "/ws")))
  (check (target-name (car calls)) => "notes.txt")
) ;let

;; stderr 覆盖写 2> 也产生写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "make 2> err.txt") "/ws")))
  (check (target-name (car calls)) => "err.txt")
) ;let

;; 2>&1 不产生文件写目标（合并到 stdout）。
(let ((calls (sh-guard-walk (bash->sh-stem "make 2>&1"))))
  (check (field (car calls) 'write-target) => #f)
) ;let

;; 输入重定向 < 不产生写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "wc -l < in.txt"))))
  (check (field (car calls) 'write-target) => #f)
) ;let

;; /dev/null 不产生写目标（空设备）。
(let ((calls (sh-guard-walk (bash->sh-stem "cmd > /dev/null"))))
  (check (field (car calls) 'write-target) => #f)
) ;let

;; 绝对路径写目标原样保留（resolve 后仍为绝对）。
(let ((calls (sh-guard-walk (bash->sh-stem "echo hi > /etc/test.txt"))))
  (check-true (string? (field (car calls) 'write-target)))
  (check (target-name (car calls)) => "test.txt")
) ;let

;; 多重重定向：> f 2> g 展开为两条 invocation，各自带一个写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "cmd > f 2> g") "/ws")))
  (check (length calls) => 2)
  (check-true
    (pair?
      (member "f" (list (target-name (car calls)) (target-name (cadr calls))))
    ) ;pair?
  ) ;check-true
  (check-true
    (pair?
      (member "g" (list (target-name (car calls)) (target-name (cadr calls))))
    ) ;pair?
  ) ;check-true
) ;let

;; 动态重定向目标 $OUT 无法静态确定 -> unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "echo hi > $OUT"))))
  (check (field (car calls) 'write-target) => 'unknown-write-target)
) ;let

;; 命令替换目标 $(mktemp) 无法静态确定 -> unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "echo hi > $(mktemp)"))))
  (check (length calls) => 2)
  (check (field (car calls) 'command) => "mktemp")
  (check (field (cadr calls) 'command) => "echo")
  (check (field (cadr calls) 'write-target) => 'unknown-write-target)
) ;let

;; ---- 变量与 cd 跟踪 ----

;; 先赋值再重定向：变量被静态展开，写目标可定。
(let ((calls (sh-guard-walk (bash->sh-stem "OUT=a.txt; echo hi > \"$OUT\"") "/ws")))
  (check (target-name (car calls)) => "a.txt")
) ;let

;; 赋值越界路径再重定向：写目标解析到 ws 的父目录下（工作区外）。
(let ((calls (sh-guard-walk (bash->sh-stem "OUT=../a.txt; echo hi > \"$OUT\"") "/ws"))
     ) ;
  (check-true (string? (field (car calls) 'write-target)))
  (check (target-name (car calls)) => "a.txt")
  (check (target-parent-name (car calls))
    =>
    (path-name (path-parent (path "/ws")))
  ) ;check
) ;let

;; cd 到子目录后重定向：相对路径按新 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "cd sub && echo hi > a.txt") "/ws")))
  (check (target-name (cadr calls)) => "a.txt")
  (check (target-parent-name (cadr calls)) => "sub")
) ;let

;; cd 到工作区外后重定向：写目标落在 ws 的父目录下。
(let ((calls (sh-guard-walk (bash->sh-stem "cd .. && echo hi > a.txt") "/ws")))
  (check (target-name (cadr calls)) => "a.txt")
  (check (target-parent-name (cadr calls))
    =>
    (path-name (path-parent (path "/ws")))
  ) ;check
) ;let

;; cd 到动态目录后重定向：cwd 不可定 -> unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "cd $D && echo hi > a.txt"))))
  (check (field (cadr calls) 'write-target) => 'unknown-write-target)
) ;let

;; 子 shell 内的 cd 不影响外层重定向：外层 echo 仍按原 cwd 解析。
(let ((calls (sh-guard-walk (bash->sh-stem "( cd /other; pwd ); echo hi > a.txt") "/ws")
      ) ;calls
     ) ;
  (check (target-name (car (last-pair calls))) => "a.txt")
  (check (target-parent-name (car (last-pair calls))) => "ws")
) ;let

;; 未赋值的变量回退到环境变量；此处未设置则无法确定。
(let ((calls (sh-guard-walk (bash->sh-stem "echo hi > \"$UNSET_VAR_GF_GUARD_12345\""))
      ) ;calls
     ) ;
  (check (field (car calls) 'write-target) => 'unknown-write-target)
) ;let

;; cd 后命令本身仍被分析，且 cwd 持续跟踪多条命令。
(let ((calls (sh-guard-walk (bash->sh-stem "cd sub; echo a > x.txt; echo b > y.txt") "/ws")
      ) ;calls
     ) ;
  (check (target-name (cadr calls)) => "x.txt")
  (check (target-parent-name (cadr calls)) => "sub")
  (check (target-name (caddr calls)) => "y.txt")
  (check (target-parent-name (caddr calls)) => "sub")
) ;let

(check-report)
