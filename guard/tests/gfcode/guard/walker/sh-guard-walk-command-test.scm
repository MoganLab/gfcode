;; sh-guard-walk-command
;; sed / cp 命令自身写目标提取的集成测试。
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
;; 可选工作目录，用于解析相对写目标。
;;
;; 返回值
;; ----
;; list?
;; 每项的 write-target：#f 无写操作、绝对路径确定写目标、
;; 'unknown-write-target 无法静态确定。命令写目标与重定向写目标
;; 各自独立展开为一条 invocation。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii gfsh parser)
  (gfcode guard walker)
) ;import
(check-set-mode! 'report-failed)

(define (field invocation key)
  (cdr (assq key invocation))
) ;define

(define (write-target-path inv)
  (let ((t (field inv 'write-target)))
    (if (and (pair? t) (eq? (car t) 'entry)) (cdr t) t)
  ) ;let
) ;define

(define (target-name inv)
  (path-name (path (write-target-path inv)))
) ;define

(define (target-parent-name inv)
  (path-name (path-parent (path (write-target-path inv))))
) ;define

;; sed 普通读取：无写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "sed -n 1p a.txt") "/ws")))
  (check (length calls) => 1)
  (check (field (car calls) 'command) => "sed")
  (check (field (car calls) 'write-target) => #f)
) ;let

;; sed 普通替换（非就地）：无写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "sed s/a/b/ a.txt") "/ws")))
  (check (field (car calls) 'write-target) => #f)
) ;let

;; sed 就地修改单文件：写目标解析为 cwd 下绝对路径。
(let ((calls (sh-guard-walk (bash->sh-stem "sed -i s/a/b/ a.txt") "/ws")))
  (check (length calls) => 1)
  (check (target-name (car calls)) => "a.txt")
  (check (target-parent-name (car calls)) => "ws")
) ;let

;; sed 就地修改多文件：每个文件一条 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "sed -i s/a/b/ a b") "/ws")))
  (check (length calls) => 2)
  (check-true (pair? (member "a" (map target-name calls))))
  (check-true (pair? (member "b" (map target-name calls))))
) ;let

;; sed 带备份后缀：原文件 + 备份文件两条 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "sed -i.bak s/a/b/ a") "/ws")))
  (check (length calls) => 2)
  (check-true (pair? (member "a" (map target-name calls))))
  (check-true (pair? (member "a.bak" (map target-name calls))))
) ;let

;; sed 就地修改工作区外文件：写目标落在 ws 的父目录下。
(let ((calls (sh-guard-walk (bash->sh-stem "sed -i s/a/b/ ../outside.txt") "/ws")))
  (check (length calls) => 1)
  (check (target-name (car calls)) => "outside.txt")
  (check (target-parent-name (car calls))
    =>
    (path-name (path-parent (path "/ws")))
  ) ;check
) ;let

;; sed 动态输入文件：unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "sed -i s/a/b/ $FILE"))))
  (check (field (car calls) 'write-target) => 'unknown-write-target)
) ;let

;; cp 单源复制：写目标为目的地。
(let ((calls (sh-guard-walk (bash->sh-stem "cp a.txt b.txt") "/ws")))
  (check (length calls) => 1)
  (check (field (car calls) 'command) => "cp")
  (check (target-name (car calls)) => "b.txt")
) ;let

;; cp 从工作区外读取、写入工作区内：写目标在工作区内，源不限制。
(let ((calls (sh-guard-walk (bash->sh-stem "cp ../a.txt b.txt") "/ws")))
  (check (length calls) => 1)
  (check (target-name (car calls)) => "b.txt")
  (check (target-parent-name (car calls)) => "ws")
) ;let

;; cp 写入工作区外：写目标落在 ws 父目录下。
(let ((calls (sh-guard-walk (bash->sh-stem "cp a.txt ../b.txt") "/ws")))
  (check (length calls) => 1)
  (check (target-name (car calls)) => "b.txt")
  (check (target-parent-name (car calls))
    =>
    (path-name (path-parent (path "/ws")))
  ) ;check
) ;let

;; cp -t 指定目标目录。
(let ((calls (sh-guard-walk (bash->sh-stem "cp -t out/ a b") "/ws")))
  (check (length calls) => 1)
  (check (target-name (car calls)) => "out")
) ;let

;; cp 动态目的地：unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "cp a $DEST"))))
  (check (field (car calls) 'write-target) => 'unknown-write-target)
) ;let

;; 未接入命令仍无命令自身写目标（保持原有行为）。
(let ((calls (sh-guard-walk (bash->sh-stem "ls -l") "/ws")))
  (check (field (car calls) 'write-target) => #f)
) ;let

;; 命令写目标与重定向写目标同时存在：各成一条 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "sed -i s/a/b/ a.txt 2> err.txt") "/ws")))
  (check (length calls) => 2)
  (check-true (pair? (member "a.txt" (map target-name calls))))
  (check-true (pair? (member "err.txt" (map target-name calls))))
) ;let

;; 命令写目标工作区外、重定向目标工作区内：两条 invocation 各自参与裁决。
(let ((calls (sh-guard-walk (bash->sh-stem "cp a ../outside.txt 2> err.txt") "/ws")))
  (check (length calls) => 2)
  (check-true (pair? (member "outside.txt" (map target-name calls))))
  (check-true (pair? (member "err.txt" (map target-name calls))))
) ;let

;; 命令路径带前缀/后缀仍按规范化名匹配。
(let ((calls (sh-guard-walk (bash->sh-stem "/usr/bin/sed -i s/a/b/ a") "/ws")))
  (check (length calls) => 1)
  (check (target-name (car calls)) => "a")
) ;let

;; ---- mv ----

;; mv 工作区内重命名：源与目的地各一条 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "mv a.txt b.txt") "/ws")))
  (check (length calls) => 2)
  (check (field (car calls) 'command) => "mv")
  (check-true (pair? (member "b.txt" (map target-name calls))))
  (check-true (pair? (member "a.txt" (map target-name calls))))
) ;let

;; mv 源为目录项变更（entry target），目的地为普通写。
(let ((calls (sh-guard-walk (bash->sh-stem "mv a.txt b.txt") "/ws")))
  (check-true
    (pair?
      (member (cons 'entry "/ws/a.txt")
        (map (lambda (c) (field c 'write-target)) calls)
      ) ;member
    ) ;pair?
  ) ;check-true
) ;let

;; mv 从工作区外移入：源越界，目的地在内。
(let ((calls (sh-guard-walk (bash->sh-stem "mv ../a.txt b.txt") "/ws")))
  (check (length calls) => 2)
  (check-true (pair? (member "b.txt" (map target-name calls))))
  (check-true (pair? (member "a.txt" (map target-name calls))))
) ;let

;; mv 写入工作区外：目的地越界。
(let ((calls (sh-guard-walk (bash->sh-stem "mv a.txt ../b.txt") "/ws")))
  (check (length calls) => 2)
  (check-true (pair? (member "b.txt" (map target-name calls))))
  (check-true (pair? (member "a.txt" (map target-name calls))))
) ;let

;; mv -t 指定目标目录：目录 + 源各一条 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "mv -t out/ a b") "/ws")))
  (check (length calls) => 3)
  (check-true (pair? (member "out" (map target-name calls))))
  (check-true (pair? (member "a" (map target-name calls))))
  (check-true (pair? (member "b" (map target-name calls))))
) ;let

;; mv 动态目的地：unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "mv a $DEST"))))
  (check-true
    (pair?
      (member 'unknown-write-target (map (lambda (c) (field c 'write-target)) calls))
    ) ;pair?
  ) ;check-true
) ;let

;; mv 命令写目标与重定向写目标同时存在：源 + 目的地 + 重定向各成一条 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "mv a b 2> err.txt") "/ws")))
  (check (length calls) => 3)
  (check-true (pair? (member "b" (map target-name calls))))
  (check-true (pair? (member "a" (map target-name calls))))
  (check-true (pair? (member "err.txt" (map target-name calls))))
) ;let

;; ---- rm ----

;; rm 单个删除目标：目录项变更写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "rm a.txt") "/ws")))
  (check (length calls) => 1)
  (check (field (car calls) 'command) => "rm")
  (check (field (car calls) 'write-target) => (cons 'entry "/ws/a.txt"))
) ;let

;; rm 选项被跳过，操作数仍是写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "rm -rf build") "/ws")))
  (check (length calls) => 1)
  (check (field (car calls) 'command) => "rm")
  (check (field (car calls) 'write-target) => (cons 'entry "/ws/build"))
) ;let

;; rm 多个删除目标：每个操作数各一条 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "rm a b c") "/ws")))
  (check (length calls) => 3)
  (check-true (pair? (member "a" (map target-name calls))))
  (check-true (pair? (member "b" (map target-name calls))))
  (check-true (pair? (member "c" (map target-name calls))))
) ;let

;; rm 删除工作区外路径：写目标落在 ws 父目录下。
(let ((calls (sh-guard-walk (bash->sh-stem "rm ../outside") "/ws")))
  (check (length calls) => 1)
  (check (target-name (car calls)) => "outside")
) ;let

;; rm 动态删除目标：unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "rm $FILE"))))
  (check (field (car calls) 'write-target) => 'unknown-write-target)
) ;let

;; rm 无操作数：unknown-write-target（fail-closed）。
(let ((calls (sh-guard-walk (bash->sh-stem "rm"))))
  (check (field (car calls) 'write-target) => 'unknown-write-target)
) ;let

;; rm 命令写目标与重定向写目标同时存在：删除目标 + 重定向各成一条 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "rm a 2> err.txt") "/ws")))
  (check (length calls) => 2)
  (check-true (pair? (member "a" (map target-name calls))))
  (check-true (pair? (member "err.txt" (map target-name calls))))
) ;let

(check-report)
