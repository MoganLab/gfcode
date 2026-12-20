;; %split-diff-by-file, %diff-file-path, %diff-file-stats, %diff-summary, %diff-stat-bar
;; 按文件拆分统一 diff，并计算每个文件和整体的增删统计。
;;
;; 语法
;; ----
;; (%split-diff-by-file lines)
;; (%diff-file-path file-lines)
;; (%diff-file-stats file-lines)
;; (%diff-summary file-stats)
;; (%diff-stat-bar added removed width)
;;
;; 参数
;; ----
;; lines：按换行符拆分的原始 diff 行列表。
;; file-lines：单个文件对应的 diff 行列表。
;; file-stats：每个元素为 (added removed binary?) 的列表。
;; added、removed：整数；width：统计条总宽度。
;;
;; 返回值
;; ----
;; %split-diff-by-file 返回列表的列表，按出现顺序保留每个文件的 diff 行。
;; %diff-file-path 返回工作区路径字符串，无 +++ 头时为 #f。
;; %diff-file-stats 返回三个值：新增行数、删除行数、是否二进制。
;; %diff-summary 返回三个值：文件数、总新增、总删除。
;; %diff-stat-bar 返回由 + 和 - 组成的定宽字符串，新增占绿色部分。

(import (scheme base) (liii check) (liii list) (liii string) (gfcode view diff))
(check-set-mode! 'report-failed)

(define (stats lines)
  (call-with-values (lambda () (%diff-file-stats lines)) list)
) ;define

(define sample
  '("diff --git a/a b/a" "--- a/a" "+++ b/a" "@@ -1 +1 @@" "-old" "+新" ""
    "diff --git a/b b/b" "--- a/b" "+++ b/b" "@@ -1,2 +1,2 @@" " same" "-before"
    "+after" "+extra")
) ;define

(check (%split-diff-by-file '()) => '())
(check (%split-diff-by-file '("diff --git a/a b/a" "@@ -1 +1 @@" "+x"))
  =>
  '(("diff --git a/a b/a" "@@ -1 +1 @@" "+x"))
) ;check
(check (%split-diff-by-file sample)
  =>
  '(("diff --git a/a b/a" "--- a/a" "+++ b/a" "@@ -1 +1 @@" "-old" "+新" "")
    ("diff --git a/b b/b" "--- a/b" "+++ b/b" "@@ -1,2 +1,2 @@" " same"
     "-before" "+after" "+extra"))
) ;check

(check (%diff-file-path (car (%split-diff-by-file sample))) => "a")
(check (%diff-file-path (cadr (%split-diff-by-file sample))) => "b")
(check (%diff-file-path '("diff --git a/x b/x" "--- a/x" "+++ /dev/null"))
  =>
  #f
) ;check
(check (%diff-file-path '("diff --git a/x b/x")) => #f)

(check (stats (car (%split-diff-by-file sample))) => (list 1 1 #f))
(check (stats (cadr (%split-diff-by-file sample))) => (list 2 1 #f))
(check (stats '("diff --git a/bin b/bin" "Binary files a/bin and b/bin differ"))
  =>
  (list 0 0 #t)
) ;check
(check (stats '("diff --git a/x b/x" "--- a/x" "+++ b/x" "@@ -1 +0,0 @@" "-a"
                "-b"))
  =>
  (list 0 2 #f)
) ;check

(let* ((groups (%split-diff-by-file sample))
       (file-stats (map (lambda (g) (stats g)) groups))
      ) ;
  (call-with-values (lambda () (%diff-summary file-stats))
    (lambda (files added removed)
      (check files => 2)
      (check added => 3)
      (check removed => 2)
    ) ;lambda
  ) ;call-with-values
) ;let*

(check (%diff-stat-bar 0 0 8) => "        ")
(check (%diff-stat-bar 4 0 8) => "++++++++")
(check (%diff-stat-bar 0 4 8) => "--------")
(check (%diff-stat-bar 2 2 8) => "++++----")
(check (%diff-stat-bar 1 3 8) => "++------")
(check (%diff-stat-bar 6 2 4) => "+++-")
(check (%diff-stat-bar 10 0 0) => "")
(check (%diff-stat-bar 1 1 7) => "+++----")
(check (string-length (%diff-stat-bar 9 0 5)) => 5)

(check-report)
