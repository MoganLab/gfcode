;; find-executables-in-path
;; 沿 PATH 搜索命令名对应的可执行文件。
;;
;; 语法
;; ----
;; (find-executables-in-path name all?)
;;
;; 参数
;; ----
;; name : string?
;; 命令名（通常为裸名）。
;; all? : boolean?
;; #f 时命中首个目录即返回；#t 时收集 PATH 中所有命中。
;;
;; 返回值
;; ----
;; (list-of string?)
;; all? 为 #f 时返回命中首个目录的结果（长度 0 或 1）；
;; all? 为 #t 时返回 PATH 中所有命中目录的结果列表。
;; 全部落空返回空列表。Windows 上只生成 PATHEXT 候选，跳过同名
;; 无扩展名脚本（如 scoop），优先 .cmd/.exe。

(import (scheme base)
  (scheme char)
  (liii check)
  (liii os)
  (liii string)
  (liii gfsh lookup)
) ;import

(check-set-mode! 'report-failed)

(when (os-windows?)
  ;; cmd 在 System32，PATH 通常含 System32：all?=#f 命中
  (let ((r (find-executables-in-path "cmd" #f)))
    (check (length r) => 1)
    (check-true (string-contains? (string-downcase (car r)) "cmd.exe"))
  ) ;let
  ;; 不存在的命令：空列表
  (check (find-executables-in-path "gfsh_no_such_cmd_xyz" #f) => '())
) ;when

(when (not (os-windows?))
  ;; /bin/sh 在多数 Unix PATH 中
  (let ((r (find-executables-in-path "sh" #f)))
    (check-true (or (= (length r) 0) (= (length r) 1)))
  ) ;let
) ;when

(check-report)
