;; windows-recycle
;; 把同卷文件加入当前用户的 Windows 回收站。
;;
;; 语法
;; ----
;; (windows-recycle absolute stat)
;;
;; 参数
;; ----
;; absolute：本地绝对路径；stat：该条目的元数据。
;;
;; 返回值
;; ----
;; 成功返回 0，不能安全回收时抛错。拒绝无回收站的卷。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path stat)
  (liii gfsh builtin recycle-bin)
) ;import
(when (os-windows?)
  (let ((st (make-path-stat 1 0 0 0 32768)))
    (check (guard (e (#t 'refused))
             (windows-recycle "\\\\invalid\\share\\file" st)
           ) ;guard
      =>
      'refused
    ) ;check
  ) ;let
) ;when

(check-report)
