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

(define (entry-target? inv)
  (let ((t (field inv 'write-target)))
    (and (pair? t) (eq? (car t) 'entry))
  ) ;let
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

;; ---- find ----

;; 只读 find：无写目标，保留一条 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "find . -name *.scm") "/ws")))
  (check (length calls) => 1)
  (check (field (car calls) 'command) => "find")
  (check (field (car calls) 'write-target) => #f)
) ;let

;; find -delete：以搜索起点作为目录项写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "find src -name x -delete") "/ws")))
  (check (length calls) => 1)
  (check (target-name (car calls)) => "src")
  (check (target-parent-name (car calls)) => "ws")
) ;let

;; find -delete 越出工作区。
(let ((calls (sh-guard-walk (bash->sh-stem "find ../outside -delete") "/ws")))
  (check (target-name (car calls)) => "outside")
) ;let

;; find -L 链接模式删除：目标不确定，fail-closed。
(let ((calls (sh-guard-walk (bash->sh-stem "find -L src -delete") "/ws")))
  (check (field (car calls) 'write-target) => 'unknown-write-target)
) ;let

;; find -fprint 输出文件按 cwd 解析；/dev/stdout 不算写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "find . -fprint out.txt") "/ws")))
  (check (target-name (car calls)) => "out.txt")
) ;let
(let ((calls (sh-guard-walk (bash->sh-stem "find . -fprint /dev/stdout") "/ws")))
  (check (field (car calls) 'write-target) => #f)
) ;let
(let ((calls (sh-guard-walk (bash->sh-stem "find . -fprint $OUT") "/ws")))
  (check-true
    (pair?
      (member 'unknown-write-target (map (lambda (c) (field c 'write-target)) calls))
    ) ;pair?
  ) ;check-true
) ;let

;; find -exec 展开为独立 invocation；{} 替换为起点绝对路径。
(let ((calls (sh-guard-walk (bash->sh-stem "find src -exec rm {} +") "/ws")))
  (check (length calls) => 2)
  (check (field (list-ref calls 1) 'command) => "rm")
  (check (target-name (list-ref calls 1)) => "src")
) ;let

;; 内嵌命令的静态越界目标与 {} 起点分别产生写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "find src -exec rm ../outside/a {} \\;") "/ws")
      ) ;calls
     ) ;
  (let ((names (map target-name (cdr calls))))
    (check-true (pair? (member "a" names)))
    (check-true (pair? (member "src" names)))
  ) ;let
) ;let

;; 多起点 {} 目标不能定到单一起点：unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "find a ../outside -exec rm {} +") "/ws"))
     ) ;
  (check (field (list-ref calls 1) 'write-target) => 'unknown-write-target)
) ;let

;; -execdir 内嵌命令按 cwd 未知处理：相对静态写目标为 unknown。
(let ((calls (sh-guard-walk (bash->sh-stem "find src -execdir rm sub/a \\;") "/ws")))
  (check (field (list-ref calls 1) 'write-target) => 'unknown-write-target)
) ;let

;; -execdir 的绝对写目标不受 cwd 影响（绝对路径需跨平台构造）。
(let ((abs-dir (string-append (if (os-windows?) "C:/ws" "/ws") "/b.txt")))
  (let ((calls (sh-guard-walk (bash->sh-stem (string-append "find src -execdir rm " abs-dir " \\;"))
                 "/ws"
               ) ;sh-guard-walk
        ) ;calls
       ) ;
    (check (target-name (list-ref calls 1)) => "b.txt")
  ) ;let
) ;let

;; 内嵌 shell -c 拒绝分析。
(check-catch 'sh-guard-analysis-error
  (sh-guard-walk (bash->sh-stem "find . -exec sh -c 'rm a' \\;") "/ws")
) ;check-catch

;; find 重定向写目标与命令写目标各自成独立 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "find src -delete 2> err.log") "/ws")))
  (check (length calls) => 2)
  (check-true (pair? (member "err.log" (map target-name calls))))
) ;let

;; ---- touch ----

;; touch 单个操作数：写目标解析为 cwd 下绝对路径，默认跟随符号链接。
(let ((calls (sh-guard-walk (bash->sh-stem "touch a.txt") "/ws")))
  (check (length calls) => 1)
  (check (field (car calls) 'command) => "touch")
  (check (target-name (car calls)) => "a.txt")
  (check (target-parent-name (car calls)) => "ws")
) ;let

;; touch 多个操作数：每个文件一条 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "touch a b c") "/ws")))
  (check (length calls) => 3)
  (check-true (pair? (member "a" (map target-name calls))))
  (check-true (pair? (member "b" (map target-name calls))))
  (check-true (pair? (member "c" (map target-name calls))))
) ;let

;; touch 选项被跳过，操作数仍是写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "touch -a -c a.txt") "/ws")))
  (check (length calls) => 1)
  (check (target-name (car calls)) => "a.txt")
) ;let

;; touch -d 取值被跳过，不误判为操作数。
(let ((calls (sh-guard-walk (bash->sh-stem "touch -d yesterday a.txt") "/ws")))
  (check (length calls) => 1)
  (check (target-name (car calls)) => "a.txt")
) ;let

;; touch -r 参考文件被跳过，不计入写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "touch -r ref a.txt") "/ws")))
  (check (length calls) => 1)
  (check (target-name (car calls)) => "a.txt")
) ;let

;; touch -h：写目标为目录项变更（entry target），不跟随最终符号链接。
(let ((calls (sh-guard-walk (bash->sh-stem "touch -h link") "/ws")))
  (check (length calls) => 1)
  (check (entry-target? (car calls)) => #t)
  (check (target-name (car calls)) => "link")
  (check (target-parent-name (car calls)) => "ws")
) ;let

;; touch 默认形式：写目标为普通写（非 entry），按写穿透路径解析。
(let ((calls (sh-guard-walk (bash->sh-stem "touch link") "/ws")))
  (check (entry-target? (car calls)) => #f)
  (check (target-name (car calls)) => "link")
  (check (target-parent-name (car calls)) => "ws")
) ;let

;; touch 删除工作区外路径：写目标落在 ws 父目录下。
(let ((calls (sh-guard-walk (bash->sh-stem "touch ../outside") "/ws")))
  (check (target-name (car calls)) => "outside")
) ;let

;; touch 动态操作数：unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "touch $FILE"))))
  (check (field (car calls) 'write-target) => 'unknown-write-target)
) ;let

;; touch 无操作数：unknown-write-target（fail-closed）。
(let ((calls (sh-guard-walk (bash->sh-stem "touch"))))
  (check (field (car calls) 'write-target) => 'unknown-write-target)
) ;let

;; touch --help：无写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "touch --help") "/ws")))
  (check (field (car calls) 'write-target) => #f)
) ;let

;; touch 命令写目标与重定向写目标同时存在：各成一条 invocation。
(let ((calls (sh-guard-walk (bash->sh-stem "touch a.txt 2> err.txt") "/ws")))
  (check (length calls) => 2)
  (check-true (pair? (member "a.txt" (map target-name calls))))
  (check-true (pair? (member "err.txt" (map target-name calls))))
) ;let

;; find -exec touch 展开为独立 invocation；{} 替换为起点绝对路径。
(let ((calls (sh-guard-walk (bash->sh-stem "find src -exec touch {} +") "/ws")))
  (check (length calls) => 2)
  (check (field (list-ref calls 1) 'command) => "touch")
  (check (target-name (list-ref calls 1)) => "src")
) ;let

(check-report)
