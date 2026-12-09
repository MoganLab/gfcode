;; command-standard-path-executable
;; 在平台标准 PATH 中查找裸名可执行文件，供 `command -p` 在当前 PATH
;; 落空时兜底；不改动宿主 PATH 环境变量。
;;
;; 语法
;; ----
;; (command-standard-path-executable name)
;;
;; 参数
;; ----
;; name : any?
;; 待查找的命令名；非字符串或含路径分隔符的名字不查找。
;;
;; 返回值
;; -----
;; string? / #f
;; 命中返回标准 PATH 下的绝对路径字符串，落空（含非字符串、带路径）返回 #f。

(import (scheme base)
  (scheme char)
  (scheme write)
  (liii check)
  (liii os)
  (liii string)
  (liii gfsh lookup)
  (liii gfsh builtin command)
) ;import

(check-set-mode! 'report-failed)

;; 1. 不存在的命令落空
(check (command-standard-path-executable "gfsh_no_such_cmd_xyz") => #f)
(check (command-standard-path-executable "") => #f)

;; 2. 非字符串不查找（展开节点由调用方先展开）
(check (command-standard-path-executable '(sh-cmd (echo "ls"))) => #f)
(check (command-standard-path-executable 42) => #f)

;; 3. 含路径分隔符的名字不查找：尊重调用者显式指定的路径
(check (command-standard-path-executable "/bin/ls") => #f)
(check (command-standard-path-executable "./ls") => #f)
(check (command-standard-path-executable "C:\\Windows\\system32\\cmd.exe")
  =>
  #f
) ;check

;; 4. 标准 PATH 中必然存在的命令命中：Windows 取 system32 的 cmd，
;;    Unix 取 /bin/sh 或 /usr/bin/sh。
(let* ((name (if (os-windows?) "cmd" "sh"))
       (hit (command-standard-path-executable name))
      ) ;
  (check (string? hit) => #t)
  (check
    (string-contains? (string-downcase hit)
      (string-append name (if (os-windows?) ".exe" ""))
    ) ;string-contains?
    =>
    #t
  ) ;check
  ;; 命中路径必须是可执行文件（复用 lookup 的判定，与执行路径一致）
  (check (file-executable? hit) => #t)
) ;let*

(check-report)
