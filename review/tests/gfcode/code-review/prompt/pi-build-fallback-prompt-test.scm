;; pi-build-fallback-prompt
;; 构建非结构化降级审查提示词。
;;
;; 语法
;; ----
;; (pi-build-fallback-prompt files)
;;
;; 参数
;; ----
;; files : list?
;; 待审查文件记录列表。
;;
;; 返回值
;; ----
;; string?
;; 组装好的非结构化提示词文本。

(import (liii check) (liii string) (gfcode code-review prompt))

(check-set-mode! 'report-failed)

(define (file-entry path lang content)
  (list (cons 'path path) (cons 'language lang) (cons 'content content))
) ;define

;; 非结构化回退提示词：文件列表 + 语言清单 + 只读审查指令。
(let* ((files (list (file-entry "src/app.py" "python" "print(1)")))
       (p (pi-build-fallback-prompt files))
      ) ;
  (check-true (string-contains? p "Review the following recently changed files"))
  (check-true (string-contains? p "- src/app.py"))
  (check-true (string-contains? p "### Python"))
  (check-true (string-contains? p "report your findings"))
) ;let*

;; Diff Review 降级提示词：保留相同的 diff 范围约束。
(let* ((files (list (list (cons 'path "src/app.ts") (cons 'status "modified"))))
       (collected (list (cons 'status 'ok)
                    (cons 'scope "changes against main")
                    (cons 'ref "main")
                    (cons 'staged #f)
                    (cons 'files files)
                    (cons 'paths '("src/app.ts"))
                    (cons 'diff "diff --git a/src/app.ts b/src/app.ts\n-old\n+new\n")
                    (cons 'inline? #t)
                  ) ;list
       ) ;collected
       (p (pi-build-fallback-prompt collected))
      ) ;
  (check-true (string-contains? p "Review the changes introduced by the following Git diff")
  ) ;check-true
  (check-true (string-contains? p "Only report issues introduced by these changes")
  ) ;check-true
  (check-true (string-contains? p "## Review Scope"))
  (check-true (string-contains? p "## Diff to Review"))
  (check-true (string-contains? p "```diff"))
  (check-true (string-contains? p "### Typescript"))
  (check-false (string-contains? p "## Files to Review"))
) ;let*

;; Diff Review 大 diff 降级提示词：给出变更文件清单，不内嵌补丁。
(let* ((files (list (list (cons 'path "big.ts") (cons 'status "modified"))))
       (collected (list (cons 'status 'ok)
                    (cons 'scope "changes against main")
                    (cons 'ref "main")
                    (cons 'staged #f)
                    (cons 'files files)
                    (cons 'paths '("big.ts"))
                    (cons 'diff (make-string 30000 #\x))
                    (cons 'inline? #f)
                  ) ;list
       ) ;collected
       (p (pi-build-fallback-prompt collected))
      ) ;
  (check-true (string-contains? p "## Changed Files"))
  (check-true (string-contains? p "- big.ts (modified)"))
  (check-true (string-contains? p "Read the diff with Bash"))
  (check-false (string-contains? p (make-string 30000 #\x)))
) ;let*

(check-report)
