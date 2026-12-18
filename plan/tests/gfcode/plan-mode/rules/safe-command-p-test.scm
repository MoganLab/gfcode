;; safe-command?
;; 判断规划态下一条 bash 命令是否只读且安全。
;;
;; 语法
;; ----
;; (safe-command? command)
;;
;; 参数
;; ----
;; command : string
;; 完整命令字符串。
;;
;; 返回值
;; ----
;; boolean
;; 命令仅含白名单只读程序与开关时为 #t；未知程序、写入重定向或命令替换为 #f。

(import (scheme base) (liii check) (gfcode plan-mode rules))
(check-set-mode! 'report-failed)
(check (map safe-command?
         '("git status" "git diff --stat" "ls | pwd" "git log && git add ."
           "git branch -D main" "ls > out" "cat 'file name'" "cat \"$(date)\""
           "git diff --output=x")
       ) ;map
  =>
  '(#t #t #t #f #f #f #t #f #f)
) ;check
(check (safe-command? #f) => #f)
(check (safe-command? "") => #f)

(check-report)
