;; parse-view-args
;; 解析 gf view / /view 共用的参数，与 run-view-cli 规则一致。
;;
;; 语法
;; ----
;; (parse-view-args args)
;;
;; 参数
;; ----
;; args : list?
;; 不含 gf view / /view 前缀的字符串列表。
;;
;; 返回值
;; ----
;; 长度为 4 的向量 #(help? ref file error)。
;; -h/--help 置 help?；--ref <ref> 置 ref；单个文件置 file；
;; 参数错误置 error（"Usage:" 或 "--ref requires a single Git reference"）。

(import (scheme base) (liii check) (liii string) (gfcode view reader))
(check-set-mode! 'report-failed)

;; 1. -h 与 --help 标记帮助
(for-each
  (lambda (flag)
    (let ((a (parse-view-args (list flag))))
      (check-true (view-args? a))
      (check-true (view-args-help? a))
      (check-false (view-args-ref a))
      (check-false (view-args-file a))
      (check-false (view-args-error a))
    ) ;let
  ) ;lambda
  '("-h" "--help")
) ;for-each

;; 2. --ref <ref> 标记引用
(let ((a (parse-view-args '("--ref" "main"))))
  (check-false (view-args-help? a))
  (check (view-args-ref a) => "main")
  (check-false (view-args-file a))
  (check-false (view-args-error a))
) ;let

;; 3. --ref 错误：缺失、空、以 - 开头、多参数
(for-each
  (lambda (args)
    (let ((a (parse-view-args args)))
      (check (view-args-error a) => "--ref requires a single Git reference")
      (check-false (view-args-ref a))
    ) ;let
  ) ;lambda
  '(("--ref")
    ("--ref" "")
    ("--ref" "  ")
    ("--ref" "--stat")
    ("--ref" "main" "a.md"))
) ;for-each

;; 4. 无参数或多个文件返回 Usage 错误
(let ((a (parse-view-args '())))
  (check (view-args-error a) => "Usage:")
) ;let
(let ((a (parse-view-args '("a.md" "b.md"))))
  (check (view-args-error a) => "Usage:")
  (check-false (view-args-file a))
) ;let

;; 5. 单个文件标记 file
(let ((a (parse-view-args '("README.md"))))
  (check-false (view-args-help? a))
  (check-false (view-args-ref a))
  (check (view-args-file a) => "README.md")
  (check-false (view-args-error a))
) ;let

;; 帮助文本包含共用说明
(check-true (string-contains? view-usage-text "Usage: gf view <file>"))
(check-true (string-contains? view-usage-text "gf view --ref <ref>"))
(check-true (string-contains? view-help-text "Syntax highlighting"))
(check-true (string-contains? view-help-text "Space or PageDown (PgDn): page down")
) ;check-true

(check-report)
