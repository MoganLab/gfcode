;; pi-prepare-code-review
;; 按是否显式指定文件区分 Diff Review 与 File Review，收集变更并构建审查请求。
;;
;; 语法
;; ----
;; (pi-prepare-code-review parsed cfg :diff-collector dc :file-collector fc :file-records fr)
;;
;; 参数
;; ----
;; parsed : alist?
;; 含 messages、review-ref 和 staged 的审查参数。
;; cfg : alist?
;; 当前运行配置。
;; diff-collector : procedure? 可选测试接缝，接收关键字参数返回 pi-collect-review-diff 结构。
;; file-collector : procedure? 可选测试接缝，接收关键字参数返回 pi-collect-changed-files 结构。
;; file-records : procedure? 可选测试接缝，接收路径列表返回文件记录。
;;
;; 返回值
;; ----
;; review-result
;; 显式指定文件时走 File Review，否则走 Diff Review。
;; Diff Review 在 diff 为空时返回 no-files，git 失败返回 review-error，
;; 有变更返回 review-session-request，其 records 携带 diff 收集结果。
;; File Review 在没有文件时返回 no-files，否则返回 review-session-request。

(import (liii check)
  (liii string)
  (gfcode code-review request)
  (gfcode code-review result)
) ;import

(check-set-mode! 'report-failed)

(define (diff-collected diff-text paths)
  (list (cons 'status (if (string-null? diff-text) 'empty 'ok))
    (cons 'scope "changes against main")
    (cons 'ref "main")
    (cons 'staged #f)
    (cons 'files
      (map (lambda (p) (list (cons 'path p) (cons 'status "modified"))) paths)
    ) ;cons
    (cons 'paths paths)
    (cons 'diff diff-text)
    (cons 'inline? #t)
  ) ;list
) ;define

(define (file-collected paths total)
  (list (cons 'paths paths)
    (cons 'total total)
    (cons 'message (if (> total (length paths)) "Reviewing first 10 files." #f))
  ) ;list
) ;define

;; Diff Review：未显式指定文件，diff 有变更
(let* ((seen #f)
       (result
         (pi-prepare-code-review '((messages)
                                   (review-ref . "main")
                                   (staged . #f))
           '()
           :diff-collector
           (lambda opts
             (set! seen opts)
             (diff-collected "diff --git a/a.scm b/a.scm\n" '("a.scm"))
           ) ;lambda
         ) ;pi-prepare-code-review
       ) ;result
      ) ;
  (check (review-session-request? result) => #t)
  (check (review-session-request-paths result) => '("a.scm"))
  (check-true (string-contains? (review-session-request-prompt result) "Diff to Review")
  ) ;check-true
  (check-true (pair? (member :ref seen)))
) ;let*

;; Diff Review：无变更返回 no-files，不调用 file-records
(let ((result (pi-prepare-code-review '((messages))
                '()
                :diff-collector (lambda opts (diff-collected "" '()))
                :file-records   (lambda (paths) (error 'should-not-call "fr"))
              ) ;pi-prepare-code-review
      ) ;result
     ) ;
  (check (review-no-files? result) => #t)
  (check-true (string-contains? (review-no-files-message result) "No changes against")
  ) ;check-true
) ;let

;; Diff Review：git 失败返回 review-error
(let ((result
        (pi-prepare-code-review '((messages))
          '()
          :diff-collector
          (lambda opts
            (list (cons 'status 'error)
              (cons 'message "git diff: fatal: bad rev")
              (cons 'scope "changes against main")
            ) ;list
          ) ;lambda
        ) ;pi-prepare-code-review
      ) ;result
     ) ;
  (check (review-error? result) => #t)
  (check-true (string-contains? (review-error-message result) "fatal: bad rev"))
) ;let

;; Diff Review：自定义 ref 透传给 diff-collector
(let ((seen-refs '()))
  (define (capture-ref parsed)
    (pi-prepare-code-review parsed
      '()
      :diff-collector
      (lambda opts
        (let ((tail (member :ref opts)))
          (set! seen-refs (cons (and tail (cadr tail)) seen-refs))
        ) ;let
        (diff-collected "diff" '("a.scm"))
      ) ;lambda
    ) ;pi-prepare-code-review
    (car seen-refs)
  ) ;define
  (check (capture-ref '((messages))) => "main")
  (check (capture-ref '((messages) (review-ref . "HEAD"))) => "HEAD")
) ;let

;; File Review：显式指定文件，走 file-collector
(let* ((seen #f)
       (result
         (pi-prepare-code-review (list (cons 'messages '("a.scm" "b.py"))
                                   (cons 'review-ref "main")
                                   (cons 'staged #t)
                                 ) ;list
           '()
           :file-collector
           (lambda opts (set! seen opts) (file-collected '("a.scm" "b.py") 2))
           :file-records
           (lambda (paths)
             (map (lambda (p) (list (cons 'path p) (cons 'language "scheme") (cons 'content "x")))
               paths
             ) ;map
           ) ;lambda
         ) ;pi-prepare-code-review
       ) ;result
      ) ;
  (check (review-session-request? result) => #t)
  (check (review-session-request-paths result) => '("a.scm" "b.py"))
  (check-true (string-contains? (review-session-request-prompt result) "## Files to Review")
  ) ;check-true
  (check-true (pair? (member :staged seen)))
) ;let*

;; File Review：没有文件返回 no-files，不调用 file-records
(let ((called #f))
  (let ((result (pi-prepare-code-review '((messages "missing"))
                  '()
                  :file-collector (lambda opts (file-collected '() 0))
                  :file-records   (lambda (paths) (set! called #t) '())
                ) ;pi-prepare-code-review
        ) ;result
       ) ;
    (check (review-no-files? result) => #t)
    (check called => #f)
  ) ;let
) ;let

(check-report)
