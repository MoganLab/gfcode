;; %highlight-diff-lines
;; 按统一 diff 中的文件、区块、增删、上下文及元信息给整行着色。
;;
;; 语法
;; ----
;; (%highlight-diff-lines lines)
;;
;; 参数
;; ----
;; lines：按换行符拆分的原始 diff 行列表。
;;
;; 返回值
;; ----
;; 带主题前景色与复位序列的等长列表，不折叠、不截断。去掉输入中的控制序列和回车，
;; 制表符展开为三个空格。区块内以 --- 或 +++ 开头的正文仍视为删除或新增。

(import (scheme base)
  (liii check)
  (liii tui text-width)
  (gfcode view diff)
  (gfcode view theme)
) ;import
(check-set-mode! 'report-failed)

(check (%highlight-diff-lines '()) => '())

(define lines
  '("diff --git a/test b/test" "index e1..e2 100644" "--- a/test" "+++ b/test"
    "@@ -1,3 +1,3 @@" " context" "-旧" "+新" "--- text" "+++ text"
    "\\ No newline at end of file" "diff --git a/b b/b" "new file mode 100644"
    "--- /dev/null" "+++ b/b" "@@ -0,0 +1 @@" "+")
) ;define

(define colors
  (list %fg-accent %fg-dim %fg-warning %fg-warning %fg-accent %fg-output
    %fg-removed %fg-added %fg-removed %fg-added %fg-dim %fg-accent %fg-dim
    %fg-warning %fg-warning %fg-accent %fg-added
  ) ;list
) ;define
(check (%highlight-diff-lines lines)
  =>
  (map (lambda (line color) (string-append color line %fg-reset)) lines colors)
) ;check
(check (map strip-ansi (%highlight-diff-lines lines)) => lines)
(check (%highlight-diff-lines '("" "\x1b;[2J+中\t文\r" "-\x1b;[32mold\x1b;[0m"
                                ""))
  =>
  (list ""
    (string-append %fg-added "+中   文" %fg-reset)
    (string-append %fg-removed "-old" %fg-reset)
    ""
  ) ;list
) ;check

(check-report)
