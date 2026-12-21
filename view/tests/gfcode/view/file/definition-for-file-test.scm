;; definition-for-file
;; 根据文件名自动匹配 highlight 语法定义。Markdown 由专用渲染器处理不走 highlight；无匹配定义时返回 #f，调用方回退纯文本。
;;
;; 语法
;; ----
;; (definition-for-file filename)
;;
;; 参数
;; ----
;; filename : string
;; 文件名或路径。
;;
;; 返回值
;; ----
;; definition? | #f
;; 匹配到的语法定义对象；Markdown 文件名或无匹配定义时为 #f。

(import (scheme base)
  (liii check)
  (only (liii highlight definition) definition-name)
  (gfcode view file)
) ;import
(check-set-mode! 'report-failed)

(check (definition-name (definition-for-file "main.cpp")) => "C++")
(check (definition-name (definition-for-file "test.scm")) => "Scheme")
(check (definition-name (definition-for-file "package.json")) => "JSON")
(check-false (definition-for-file "notes.md"))
(check-false (definition-for-file "notes.markdown"))
(check-false (definition-for-file "unknown.xyz"))

(check-report)
