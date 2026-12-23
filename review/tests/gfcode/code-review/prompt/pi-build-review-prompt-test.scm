;; pi-build-review-prompt
;; 构建结构化代码审查提示词，包含 JSON 输出契约与语言规则清单。
;;
;; 语法
;; ----
;; (pi-build-review-prompt files)
;;
;; 参数
;; ----
;; files : list?
;; 待审查文件记录列表。
;;
;; 返回值
;; ----
;; string?
;; 组装好的结构化审查提示词文本。文件内容按 Unicode 码点截断，保留完整字符。

(import (liii check)
  (liii string)
  (liii unicode)
  (liii json)
  (gfcode code-review prompt)
) ;import

(check-set-mode! 'report-failed)

(define (file-entry path lang content)
  (list (cons 'path path) (cons 'language lang) (cons 'content content))
) ;define

;; 含 JSON 结构化输出契约、严重级说明、空 findings 约定、分语言清单与文件列表。
(let* ((files (list (file-entry "src/app.ts" "typescript" "const x = 1;")
                (file-entry "notes.txt" #f "hello")
              ) ;list
       ) ;files
       (p (pi-build-review-prompt files))
      ) ;
  (check-true (string-contains? p "Return your findings as JSON"))
  (check-true (string-contains? p "\"findings\": [{\"severity\":"))
  (check-true (string-contains? p "CRITICAL: Security vulnerabilities"))
  (check-true (string-contains? p "HIGH: Bugs"))
  (check-true (string-contains? p "MEDIUM: Anti-patterns"))
  (check-true (string-contains? p "INFO: Style improvements"))
  (check-true (string-contains? p "Focus areas by language:"))
  (check-true (string-contains? p "### Typescript"))
  (check-true (string-contains? p "- Type safety:"))
  (check-true (string-contains? p "If no issues are found, return: `{\"findings\": []}`")
  ) ;check-true
  (check-true (string-contains? p "## Files to Review"))
  (check-true (string-contains? p "### src/app.ts (typescript)"))
  (check-true (string-contains? p "const x = 1;"))
  (check-true (string-contains? p "### notes.txt"))
  (check-false (string-contains? p "### notes.txt (typescript)"))
  (check-false (string-contains? p "### Python"))
) ;let*

;; 文件内容超过 4000 字符时截断
(let* ((long-content (make-string 5000 #\x))
       (files (list (file-entry "big.ts" "typescript" long-content)))
       (p (pi-build-review-prompt files))
      ) ;
  (check-true (string-contains? p "[truncated]"))
  (check (< (string-length p) 6500) => #t)
) ;let*

;; 直接传入未截断的文件内容时，提示词和序列化的 JSON 也必须是合法 UTF-8。
(for-each
  (lambda (last-char)
    (let* ((prefix (string-append (make-string 3999 #\a) last-char))
           (entry (file-entry "test.scm" "scheme" (string-append prefix "尾")))
           (prompt (pi-build-review-prompt (list entry)))
           (body (json->string (list (cons "content" prompt))))
          ) ;
      (check-true (string-contains? prompt (string-append prefix "\n[truncated]")))
      (check (utf8-replace-invalid prompt) => prompt)
      (check (utf8-replace-invalid body) => body)
    ) ;let*
  ) ;lambda
  '("中" "🌟")
) ;for-each

;; 空文件列表也能生成合法提示词（文件段为空）
(let ((p (pi-build-review-prompt '())))
  (check-true (string-contains? p "## Files to Review"))
  (check-false (string-contains? p "### "))
) ;let

;; Diff Review：inline diff，仅审查本次变更

(define (diff-collected diff-text files)
  (list (cons 'status 'ok)
    (cons 'scope "changes against main")
    (cons 'ref "main")
    (cons 'staged #f)
    (cons 'files files)
    (cons 'paths (map (lambda (f) (cdr (assoc 'path f))) files))
    (cons 'diff diff-text)
    (cons 'inline? #t)
  ) ;list
) ;define

(let* ((files (list (list (cons 'path "src/app.ts") (cons 'status "modified"))))
       (diff-text "diff --git a/src/app.ts b/src/app.ts\n--- a/src/app.ts\n+++ b/src/app.ts\n@@ -1 +1 @@\n-const x = 1;\n+const x = 0;\n"
       ) ;diff-text
       (p (pi-build-review-prompt (diff-collected diff-text files)))
      ) ;
  (check-true (string-contains? p "Review the changes introduced by the following Git diff")
  ) ;check-true
  (check-true (string-contains? p "Only report issues introduced by these changes")
  ) ;check-true
  (check-true (string-contains? p "Do not report pre-existing issues"))
  (check-true (string-contains? p "Return your findings as JSON"))
  (check-true (string-contains? p "CRITICAL: Security vulnerabilities"))
  (check-true (string-contains? p "### Typescript"))
  (check-true (string-contains? p "## Review Scope"))
  (check-true (string-contains? p "changes against main"))
  (check-true (string-contains? p "## Diff to Review"))
  (check-true (string-contains? p "```diff"))
  (check-true (string-contains? p diff-text))
  (check-false (string-contains? p "## Files to Review"))
  (check-true (string-contains? p "If no issues are found, return: `{\"findings\": []}`")
  ) ;check-true
) ;let*

;; Diff Review：大 diff，不内嵌补丁，改为分段读取指令
(let* ((big (string-append "diff --git a/big b/big\n" (make-string 30000 #\x)))
       (files (list (list (cons 'path "big.ts") (cons 'status "modified"))
                (list (cons 'path "del.py") (cons 'status "deleted"))
              ) ;list
       ) ;files
       (collected (list (cons 'status 'ok)
                    (cons 'scope "changes against main")
                    (cons 'ref "main")
                    (cons 'staged #f)
                    (cons 'files files)
                    (cons 'paths '("big.ts" "del.py"))
                    (cons 'diff big)
                    (cons 'inline? #f)
                  ) ;list
       ) ;collected
       (p (pi-build-review-prompt collected))
      ) ;
  (check-true (string-contains? p "Review the changes introduced by the following Git diff")
  ) ;check-true
  (check-true (string-contains? p "## Changed Files"))
  (check-true (string-contains? p "- big.ts (modified)"))
  (check-true (string-contains? p "- del.py (deleted)"))
  (check-true (string-contains? p "The diff is too large to inline"))
  (check-true (string-contains? p
                "git diff --no-color --no-ext-diff --no-textconv --end-of-options main -- -- <path>"
              ) ;string-contains?
  ) ;check-true
  (check-true (string-contains? p "Cover every changed file before reporting"))
  (check-false (string-contains? p big))
) ;let*

;; Diff Review：--staged 使用 --cached 命令
(let* ((files (list (list (cons 'path "s.scm") (cons 'status "added"))))
       (collected (list (cons 'status 'ok)
                    (cons 'scope "staged changes")
                    (cons 'ref "main")
                    (cons 'staged #t)
                    (cons 'files files)
                    (cons 'paths '("s.scm"))
                    (cons 'diff "diff --git a/s.scm b/s.scm\n")
                    (cons 'inline? #f)
                  ) ;list
       ) ;collected
       (p (pi-build-review-prompt collected))
      ) ;
  (check-true (string-contains? p "staged changes"))
  (check-true (string-contains? p
                "git diff --no-color --no-ext-diff --no-textconv --cached --end-of-options -- -- <path>"
              ) ;string-contains?
  ) ;check-true
) ;let*

(check-report)
