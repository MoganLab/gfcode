;; questionnaire-branches
;; 从标准问答记录按指定叶投影并追加，不依赖物理末行。
;;
;; 语法
;; ----
;; (pi-build-session-projection entries leaf)
;;
;; 参数
;; ----
;; entries：golden 会话，包含旧结果和同一问题的两个结果分支。
;;
;; 返回值
;; ----
;; 保留活动分支的 details，旧结果不生成 details。
(import (scheme base)
  (liii json)
  (liii check)
  (liii path)
  (liii uuid)
  (liii pi ai message)
  (liii pi code core compaction session)
  (liii pi code core session-entry)
  (liii pi code core session-projection)
  (liii pi code core session-manager append)
) ;import
(check-set-mode! 'report-failed)

(define fixture "tests/fixtures/questionnaire/branches.jsonl")

(define entries (pi-read-session-entries fixture))
(for-each
  (lambda (leaf cancelled)
    (let-values (((msgs state diag) (pi-build-session-projection entries leaf)))
      (let* ((m (car (reverse msgs))) (d (pi-tool-result-message-details m)))
        (check (pi-tool-result-message-details (cadr msgs)) => #f)
        (check (pi-tool-result-message-tool-call-id m) => "q1")
        (check (json-ref d "cancelled") => cancelled)
        (check (vector-length (json-ref d "answers")) => (if cancelled 0 2))
      ) ;let*
    ) ;let-values
  ) ;lambda
  '("answered" "cancelled")
  '(#f #t)
) ;for-each
(let ((file (path->string (path-join (path-temp-dir) (uuid4)))))
  (dynamic-wind (lambda () (path-write-text file (path-read-text fixture)))
    (lambda ()
      (append-session-entry-at-leaf! file
        "answered"
        (lambda (id parent ts)
          (pi-session-message-entry id parent ts (pi-user-message "continue"))
        ) ;lambda
      ) ;append-session-entry-at-leaf!
      (check
        (json-ref (car (reverse (pi-read-session-entries file))) "parentId")
        =>
        "answered"
      ) ;check
    ) ;lambda
    (lambda () (delete-file file))
  ) ;dynamic-wind
) ;let

(check-report)
