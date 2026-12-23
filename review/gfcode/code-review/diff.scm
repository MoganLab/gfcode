;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; Diff Review 的变更收集：按比较范围获取 unified diff 与完整变更清单，
;; 不再回退到 HEAD~1，也不把变更裁剪成“前 N 个文件”。显式指定文件时
;; 仍由 (gfcode code-review files) 走 File Review，本模块只负责 Diff Review。

(define-library (gfcode code-review diff)
  (import (scheme base)
    (scheme char)
    (liii string)
    (liii list)
    (liii pi code core tools read)
    (liii pi code core tools bash)
    (gfcode view git)
  ) ;import
  (export PI_REVIEW_DIFF_MAX_CHARS pi-collect-review-diff pi-review-diff-scope
    pi-review-diff-command pi-review-files-command pi-review-staged-diff-command
    pi-review-staged-files-command
  ) ;export
  (begin

    ;; Diff Review 内嵌提示词的内容预算（字符数）。不超过预算时把完整 unified
    ;; diff 直接放进提示词；超过预算时改为只内嵌变更文件清单与准确的比较
    ;; 范围，要求模型通过 Bash 分文件、分段读取剩余 diff。
    (define PI_REVIEW_DIFF_MAX_CHARS 24000)

    (define (pi-review-diff-scope ref staged)
      (if staged "staged changes" (string-append "changes against " ref))
    ) ;define

    (define (pi-review-diff-command ref)
      (string-append "git diff --no-color --no-ext-diff --no-textconv "
        "--end-of-options " ref " --"
      ) ;string-append
    ) ;define

    (define (pi-review-files-command ref)
      (string-append "git diff --name-status --no-renames --no-color "
        "--no-ext-diff --no-textconv --end-of-options " ref " --"
      ) ;string-append
    ) ;define

    (define (pi-review-staged-diff-command)
      "git diff --no-color --no-ext-diff --no-textconv --cached --end-of-options --"
    ) ;define

    (define (pi-review-staged-files-command)
      "git diff --name-status --no-renames --no-color --no-ext-diff --no-textconv --cached --end-of-options --"
    ) ;define

    (define (%shell-quote text)
      (if (%safe-ref? text)
        text
        (string-append "'" (string-replace text "'" "'\\''") "'")
      ) ;if
    ) ;define

    (define (%safe-ref? ref)
      (string-every
        (lambda (ch)
          (or (char-alphabetic? ch)
            (char-numeric? ch)
            (memv ch '(#\. #\_ #\/ #\~ #\- #\^ #\@ #\+))
          ) ;or
        ) ;lambda
        ref
      ) ;string-every
    ) ;define

    (define (%diff-command ref staged)
      (if staged
        (pi-review-staged-diff-command)
        (string-append "git diff --no-color --no-ext-diff --no-textconv "
          "--end-of-options "
          (%shell-quote ref)
          " --"
        ) ;string-append
      ) ;if
    ) ;define

    (define (%files-command ref staged)
      (if staged
        (pi-review-staged-files-command)
        (string-append "git diff --name-status --no-renames --no-color "
          "--no-ext-diff --no-textconv --end-of-options "
          (%shell-quote ref)
          " --"
        ) ;string-append
      ) ;if
    ) ;define

    (define (%default-runner command timeout)
      (pi-execute-bash (list (cons "command" command) (cons "timeout" timeout))
        :timeout timeout
      ) ;pi-execute-bash
    ) ;define

    (define (%run runner command timeout)
      (let-values (((text is-error?) (runner command timeout)))
        (if is-error? (values #f text) (values text #f))
      ) ;let-values
    ) ;define

    (define (%parse-file-line line)
      (if (string-null? (string-trim-both line))
        #f
        (let* ((parts (string-split line "\t"))
               (raw-status (if (pair? parts) (car parts) ""))
               (code (if (string-null? raw-status) "" (substring raw-status 0 1)))
               (path (and (>= (length parts) 2) (last parts)))
              ) ;
          (cond ((not path) #f)
                ((string=? code "M") (list (cons 'path path) (cons 'status "modified")))
                ((string=? code "A") (list (cons 'path path) (cons 'status "added")))
                ((string=? code "D") (list (cons 'path path) (cons 'status "deleted")))
                ((string=? code "R")
                 (if (>= (length parts) 3)
                   (list (cons 'path path)
                     (cons 'status "renamed")
                     (cons 'from (list-ref parts 2))
                   ) ;list
                   (list (cons 'path path) (cons 'status "renamed"))
                 ) ;if
                ) ;
                ((string=? code "C")
                 (if (>= (length parts) 3)
                   (list (cons 'path path) (cons 'status "copied") (cons 'from (list-ref parts 2)))
                   (list (cons 'path path) (cons 'status "copied"))
                 ) ;if
                ) ;
                (else (list (cons 'path path) (cons 'status "modified")))
          ) ;cond
        ) ;let*
      ) ;if
    ) ;define

    (define (pi-collect-review-diff . opts)
      (let* ((ref (pi-keyword-value :ref opts "main"))
             (staged (pi-keyword-value :staged opts #f))
             (runner (pi-keyword-value :runner opts %default-runner))
             (timeout (pi-keyword-value :timeout opts 600))
             (max-chars (pi-keyword-value :max-chars opts PI_REVIEW_DIFF_MAX_CHARS))
            ) ;
        (let-values (((diff-text diff-err) (%run runner (%diff-command ref staged) timeout)))
          (cond
            (diff-err
              (list (cons 'status 'error)
                (cons 'message (string-append "git diff: " (or diff-err "failed")))
                (cons 'scope (pi-review-diff-scope ref staged))
                (cons 'ref ref)
                (cons 'staged staged)
                (cons 'files '())
                (cons 'diff #f)
              ) ;list
            ) ;diff-err
            ((string-null? (string-trim-both diff-text))
             (list (cons 'status 'empty)
               (cons 'message #f)
               (cons 'scope (pi-review-diff-scope ref staged))
               (cons 'ref ref)
               (cons 'staged staged)
               (cons 'files '())
               (cons 'diff "")
             ) ;list
            ) ;
            (else
              (let-values (((files-text files-err) (%run runner (%files-command ref staged) timeout)))
                (let* ((raw-files (if files-err '() (string-split files-text "\n")))
                       (files (filter (lambda (e) e) (map %parse-file-line raw-files)))
                       (paths
                         (map (lambda (e) (cdr (assoc 'path e))) files)
                       ) ;paths
                       (inline? (< (string-length diff-text) max-chars))
                      ) ;
                  (list (cons 'status 'ok)
                    (cons 'message #f)
                    (cons 'scope (pi-review-diff-scope ref staged))
                    (cons 'ref ref)
                    (cons 'staged staged)
                    (cons 'files files)
                    (cons 'paths paths)
                    (cons 'diff diff-text)
                    (cons 'inline? inline?)
                  ) ;list
                ) ;let*
              ) ;let-values
            ) ;else
          ) ;cond
        ) ;let-values
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
