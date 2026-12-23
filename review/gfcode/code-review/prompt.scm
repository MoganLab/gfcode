;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode code-review prompt)
  (import (scheme base)
    (liii string)
    (liii list)
    (liii pi code core tools truncate)
    (gfcode code-review diff)
    (gfcode code-review files)
    (gfcode code-review language)
  ) ;import
  (export pi-build-review-prompt pi-build-fallback-prompt)
  (begin

    (define (%field key entry default)
      (let ((pair (assoc key entry)))
        (if pair (cdr pair) default)
      ) ;let
    ) ;define

    (define (%truncate content)
      (let-values (((truncated truncated?) (pi-truncate-line content PI_REVIEW_MAX_FILE_CHARS)))
        (if truncated? (string-append truncated "\n[truncated]") truncated)
      ) ;let-values
    ) ;define

    (define (%unique items)
      (let loop
        ((rest items) (acc '()))
        (cond ((null? rest) (reverse acc))
              ((member (car rest) acc) (loop (cdr rest) acc))
              (else (loop (cdr rest) (cons (car rest) acc)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%languages files)
      (%unique
        (filter (lambda (l) l) (map (lambda (f) (%field 'language f #f)) files))
      ) ;%unique
    ) ;define

    (define (%diff-languages files)
      (%unique
        (filter (lambda (l) l)
          (map (lambda (f) (pi-detect-language (%field 'path f ""))) files)
        ) ;filter
      ) ;%unique
    ) ;define

    (define (%format-file-block entry)
      (let* ((path (%field 'path entry ""))
             (language (%field 'language entry #f))
             (content (%truncate (or (%field 'content entry "") "")))
            ) ;
        (string-append "### "
          path
          (if language (string-append " (" language ")") "")
          "\n```\n"
          content
          "\n```"
        ) ;string-append
      ) ;let*
    ) ;define

    (define (%format-files files)
      (string-join (map %format-file-block files) "\n\n")
    ) ;define

    (define (%review-contract)
      (string-append "Return your findings as JSON in this exact format:\n\n"
        "```json\n"
        "{\"findings\": [{\"severity\": \"CRITICAL|HIGH|MEDIUM|INFO\", \"file\": \"path\", \"line\": 42, \"category\": \"category\", \"message\": \"description\", \"suggestion\": \"fix\"}]}\n"
        "```\n\n" "Severity guide:\n"
        "- CRITICAL: Security vulnerabilities, data loss risks, crash-inducing bugs\n"
        "- HIGH: Bugs, unhandled errors, type safety violations\n"
        "- MEDIUM: Anti-patterns, maintainability issues, naming problems\n"
        "- INFO: Style improvements, minor optimizations\n"
      ) ;string-append
    ) ;define

    ;; File Review：审查完整文件内容。
    (define (pi-build-file-review-prompt files)
      (string-append "Review the following files for code quality issues.\n\n"
        (%review-contract)
        "\nFocus areas by language:"
        (pi-build-language-section (%languages files))
        "\n\nIf no issues are found, return: `{\"findings\": []}`\n\n"
        "## Files to Review\n\n"
        (%format-files files)
      ) ;string-append
    ) ;define

    (define (%diff-scope-section collected)
      (string-append "## Review Scope\n\n" (cdr (assoc 'scope collected)))
    ) ;define

    (define (%format-file-list-entry entry)
      (let ((path (%field 'path entry "")) (status (%field 'status entry "modified")))
        (string-append "- " path " (" status ")")
      ) ;let
    ) ;define

    ;; Diff Review：仅审查本次变更引入的问题。
    (define (pi-build-diff-review-prompt collected)
      (let* ((diff-text (cdr (assoc 'diff collected)))
             (inline? (cdr (assoc 'inline? collected)))
             (files (cdr (assoc 'files collected)))
             (langs (%diff-languages files))
            ) ;
        (string-append "Review the changes introduced by the following Git diff.\n\n"
          "Only report issues introduced by these changes. "
          "Do not report pre-existing issues in unchanged code. "
          "You may read surrounding code and related files to understand the "
          "context, but the review scope is the diff, not the entire files. "
          "Consider additions, deletions, renames and copies. "
          "Use actual file paths and source line numbers for findings.\n\n"
          (%review-contract)
          "\nFocus areas by language:"
          (pi-build-language-section langs)
          "\n\nIf no issues are found, return: `{\"findings\": []}`\n\n"
          (%diff-scope-section collected)
          "\n\n"
          (if inline?
            (string-append "## Diff to Review\n\n```diff\n" diff-text "\n```")
            (%diff-large-section collected)
          ) ;if
        ) ;string-append
      ) ;let*
    ) ;define

    ;; 大 diff：不内嵌完整补丁，改为给出变更文件清单与准确的比较范围，
    ;; 要求模型通过 Bash 分文件、分段读取剩余 diff。
    (define (%diff-large-section collected)
      (let* ((files (cdr (assoc 'files collected)))
             (ref (cdr (assoc 'ref collected)))
             (staged (cdr (assoc 'staged collected)))
             (diff-cmd (if staged
                         "git diff --no-color --no-ext-diff --no-textconv --cached --end-of-options --"
                         (string-append "git diff --no-color --no-ext-diff --no-textconv "
                           "--end-of-options " ref " --"
                         ) ;string-append
                       ) ;if
             ) ;diff-cmd
             (file-cmd (if staged
                         "git diff --name-status --no-color --no-ext-diff --no-textconv --cached --end-of-options --"
                         (string-append "git diff --name-status --no-color --no-ext-diff "
                           "--no-textconv --end-of-options " ref " --"
                         ) ;string-append
                       ) ;if
             ) ;file-cmd
             (file-list (string-join (map %format-file-list-entry files) "\n"))
            ) ;
        (string-append "## Changed Files\n\n" file-list
          "\n\n## Diff to Review\n\n"
          "The diff is too large to inline. Read it in chunks with Bash.\n\n"
          "List every changed file with:\n\n" "```\n" file-cmd "\n```\n\n"
          "Inspect one file at a time with:\n\n" "```\n" diff-cmd
          " -- <path>\n```\n\n"
          "Cover every changed file before reporting. If you cannot finish, "
          "state which files you did not review instead of reporting a partial "
          "review as complete.\n"
        ) ;string-append
      ) ;let*
    ) ;define

    ;; 统一入口：根据 records 形态分发到 Diff Review 或 File Review。
    (define (pi-build-review-prompt records)
      (if (and (pair? records) (assoc 'status records))
        (pi-build-diff-review-prompt records)
        (pi-build-file-review-prompt records)
      ) ;if
    ) ;define

    (define (%format-file-list files)
      (string-join
        (map (lambda (f) (string-append "- " (%field 'path f ""))) files)
        "\n"
      ) ;string-join
    ) ;define

    ;; Diff Review 降级提示词：保留相同的 diff 范围约束。
    (define (%diff-fallback-prompt collected)
      (let* ((diff-text (cdr (assoc 'diff collected)))
             (inline? (cdr (assoc 'inline? collected)))
             (files (cdr (assoc 'files collected)))
             (langs (%diff-languages files))
            ) ;
        (string-append "Review the changes introduced by the following Git diff for code "
          "quality issues. Only report issues introduced by these changes, not "
          "pre-existing issues in unchanged code. Read surrounding code for "
          "context, but the review scope is the diff.\n\n"
          "## Format\n\n"
          "For each finding, state:\n"
          "- **Severity**: CRITICAL, HIGH, MEDIUM, or INFO\n"
          "- **File** and **line number**\n"
          "- **Category** (security, error-handling, type-safety, naming, etc.)\n"
          "- **Issue** and **suggestion**\n\n"
          "Focus areas:"
          (pi-build-language-section langs)
          "\n\n"
          (%diff-scope-section collected)
          "\n\n"
          (if inline?
            (string-append "## Diff to Review\n\n```diff\n" diff-text "\n```")
            (string-append "## Changed Files\n\n"
              (string-join (map %format-file-list-entry files) "\n")
              "\n\nRead the diff with Bash and review every changed file."
            ) ;string-append
          ) ;if
        ) ;string-append
      ) ;let*
    ) ;define

    ;; File Review 降级提示词：审查完整文件。
    (define (%file-fallback-prompt files)
      (string-append "Review the following recently changed files for code quality issues. Read each file, then report findings.\n\n"
        "## Format\n\n"
        "For each finding, state:\n"
        "- **Severity**: CRITICAL, HIGH, MEDIUM, or INFO\n"
        "- **File** and **line number**\n"
        "- **Category** (security, error-handling, type-safety, naming, etc.)\n"
        "- **Issue** and **suggestion**\n\n"
        "Focus areas:"
        (pi-build-language-section (%languages files))
        "\n\n"
        "## Files to Review\n\n"
        (%format-file-list files)
        "\n\n"
        "Read each file, identify issues, and report your findings."
      ) ;string-append
    ) ;define

    (define (pi-build-fallback-prompt records)
      (if (and (pair? records) (assoc 'status records))
        (%diff-fallback-prompt records)
        (%file-fallback-prompt records)
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
