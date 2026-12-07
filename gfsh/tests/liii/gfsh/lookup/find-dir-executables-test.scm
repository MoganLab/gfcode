;; find-dir-executables
;; 在单个目录内按候选文件名列表查找可执行文件。
;;
;; 语法
;; ----
;; (find-dir-executables dir candidates all?)
;;
;; 参数
;; ----
;; dir : string?
;; 目录路径。
;; candidates : (list-of string?)
;; 候选文件名列表（通常由 name->candidates 生成）。
;; all? : boolean?
;; #f 时命中首个即返回单元素列表；#t 时收集全部命中。
;;
;; 返回值
;; ----
;; (list-of string?)
;; all? 为 #f 时返回命中首个的完整路径列表（长度 0 或 1）；
;; all? 为 #t 时返回该目录内所有命中候选的完整路径列表（保持候选顺序）。

(import (scheme base)
  (scheme char)
  (liii check)
  (liii os)
  (liii string)
  (liii gfsh lookup)
) ;import

(check-set-mode! 'report-failed)

(when (os-windows?)
  ;; System32 内 cmd.exe 存在：all?=#f 命中首个
  (let ((r (find-dir-executables "C:\\Windows\\System32"
             '("cmd.com" "cmd.exe" "cmd.bat")
             #f
           ) ;find-dir-executables
        ) ;r
       ) ;
    (check (length r) => 1)
    (check-true (string-contains? (string-downcase (car r)) "cmd.exe"))
  ) ;let
  ;; 候选均不存在：空列表
  (check (find-dir-executables "C:\\Windows\\System32" '("no_such_xxx.exe") #f)
    =>
    '()
  ) ;check
  ;; 不存在的目录：空列表
  (check (find-dir-executables "C:\\no\\such\\dir" '("cmd.exe") #f) => '())
) ;when

(check-report)
