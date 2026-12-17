;; pi-worker-handle-job compact
;; TUI /compact worker job：压缩当前会话、显示状态并保留失败前历史。
;;
;; 语法
;; ----
;; (pi-worker-handle-job '(compact) parsed cfg sfile-box event-chan abort-chan)
;;
;; 参数
;; ----
;; sfile-box : vector，首项为当前会话路径或 #f。
;; cfg : alist，request-fn 为确定性摘要请求桩。
;;
;; 返回值
;; ----
;; 通过 event-chan 回传状态、压缩完成及 worker 结算事件。失败时不写入压缩条目。
(import (scheme base)
  (liii check)
  (liii go)
  (liii list)
  (liii path)
  (liii shutil)
  (liii string)
  (liii uuid)
  (liii pi ai message)
  (liii pi code cli args)
  (liii pi code core compaction session)
  (liii pi code core session-manager)
  (liii pi code core session-projection)
  (gfcode app interactive worker)
) ;import

(check-set-mode! 'report-failed)

(define (%tmp-dir)
  (path->string (path-join (path-temp-dir) (uuid4)))
) ;define

(define (%write-settings! dir)
  (path-mkdir dir :parents #t :exist-ok #t)
  (path-write-text (path-join dir (path "settings.json"))
    "{\"compaction\":{\"enabled\":true,\"reserveTokens\":0,\"keepRecentTokens\":10}}"
  ) ;path-write-text
) ;define

(define (%write-session! file short?)
  (save-session-header! file "compact-test" "2026-12-17T00:00:00.000Z" ".")
  (persist-new-messages! file
    '()
    (if short?
      (list (pi-user-message "only one message"))
      (list (pi-user-message (string-append "old-history " (make-string 400 #\o)))
        (pi-assistant-message (list (pi-text-block "old-answer")))
        (pi-user-message (string-append "recent-question " (make-string 400 #\r)))
        (pi-assistant-message (list (pi-text-block "recent-answer")))
      ) ;list
    ) ;if
  ) ;persist-new-messages!
) ;define

(define (%events ch)
  (let loop
    ((ev (chan-try-recv! ch #f)) (out '()))
    (if ev (loop (chan-try-recv! ch #f) (cons ev out)) (reverse out))
  ) ;let
) ;define

;; No current session must not create an empty file or call the summary provider.
(let* ((dir (%tmp-dir))
       (calls 0)
       (cfg
         (list (cons 'config-dir dir)
           (cons 'provider "test")
           (cons 'request-fn (lambda args (set! calls (+ calls 1)) #f))
         ) ;list
       ) ;cfg
       (box (vector #f))
       (events (make-chan 8))
      ) ;
  (path-mkdir dir :parents #t :exist-ok #t)
  (pi-worker-handle-job '(compact) (parse-pi-args '()) cfg box events #f)
  (check (vector-ref box 0) => #f)
  (check calls => 0)
  (check-true
    (pair?
      (filter
        (lambda (ev)
          (and (eq? (car ev) 'tps_report)
            (string-contains? (cadr ev) "No active session")
          ) ;and
        ) ;lambda
        (%events events)
      ) ;filter
    ) ;pair?
  ) ;check-true
  (rmtree dir)
) ;let*

;; A short history is reported and left unchanged.
(let* ((dir (%tmp-dir))
       (file (path->string (path-join dir (path "session.jsonl"))))
       (cfg
         (list (cons 'config-dir dir)
           (cons 'provider "test")
           (cons 'request-fn
             (lambda args (pi-assistant-message (list (pi-text-block "digest"))))
           ) ;cons
         ) ;list
       ) ;cfg
       (box (vector file))
       (events (make-chan 8))
      ) ;
  (%write-settings! dir)
  (%write-session! file #t)
  (let ((before (length (pi-read-session-entries file))))
    (pi-worker-handle-job '(compact) (parse-pi-args '()) cfg box events #f)
    (check (length (pi-read-session-entries file)) => before)
  ) ;let
  (let ((seen (%events events)))
    (check-true
      (pair?
        (filter
          (lambda (ev)
            (and (eq? (car ev) 'tps_report)
              (string-contains? (cadr ev) "Compaction failed")
            ) ;and
          ) ;lambda
          seen
        ) ;filter
      ) ;pair?
    ) ;check-true
    (check-true (pair? (member '(agent_settled #f) seen)))
  ) ;let
  (rmtree dir)
) ;let*

;; A summary provider error must not append a compaction entry or lose history.
(let* ((dir (%tmp-dir))
       (file (path->string (path-join dir (path "session.jsonl"))))
       (cfg
         (list (cons 'config-dir dir)
           (cons 'provider "test")
           (cons 'request-fn
             (lambda args
               (pi-assistant-message '()
                 :stop-reason   "error"
                 :error-message "summary unavailable"
               ) ;pi-assistant-message
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;cfg
       (box (vector file))
       (events (make-chan 8))
      ) ;
  (%write-settings! dir)
  (%write-session! file #f)
  (let ((before (length (pi-read-session-entries file))))
    (pi-worker-handle-job '(compact) (parse-pi-args '()) cfg box events #f)
    (check (length (pi-read-session-entries file)) => before)
  ) ;let
  (let ((seen (%events events)))
    (check-true
      (pair?
        (filter
          (lambda (ev)
            (and (eq? (car ev) 'tps_report)
              (string-contains? (cadr ev) "Compaction failed")
            ) ;and
          ) ;lambda
          seen
        ) ;filter
      ) ;pair?
    ) ;check-true
    (check-false (member (list 'session_history_rebuild file) seen))
    (check-true (pair? (member '(agent_settled #f) seen)))
  ) ;let
  (rmtree dir)
) ;let*

;; Success writes one compaction entry, refreshes the visible history and settles the job.
(let* ((dir (%tmp-dir))
       (file (path->string (path-join dir (path "session.jsonl"))))
       (summaries 0)
       (cfg
         (list (cons 'config-dir dir)
           (cons 'provider "test")
           (cons 'request-fn
             (lambda args
               (set! summaries (+ summaries 1))
               (pi-assistant-message (list (pi-text-block "digest-summary")))
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;cfg
       (box (vector file))
       (events (make-chan 8))
      ) ;
  (%write-settings! dir)
  (%write-session! file #f)
  (pi-worker-handle-job '(compact) (parse-pi-args '()) cfg box events #f)
  (let* ((seen (%events events))
         (entries (pi-read-session-entries file))
         (compactions
           (filter
             (lambda (entry) (equal? (cdr (assoc "type" entry)) "compaction"))
             entries
           ) ;filter
         ) ;compactions
        ) ;
    (check summaries => 1)
    (check (length compactions) => 1)
    (check-true (pair? (member (list 'session_history_rebuild file) seen)))
    (check-true (pair? (member '(compaction) seen)))
    (check-true (pair? (member '(agent_settled #f) seen)))
    (check-true
      (pair?
        (filter
          (lambda (ev)
            (and (eq? (car ev) 'tps_report) (string-contains? (cadr ev) "Compacted"))
          ) ;lambda
          seen
        ) ;filter
      ) ;pair?
    ) ;check-true
    (let-values (((msgs state diag) (pi-build-session-projection entries)))
      (let ((content (string-join (map pi-user-message-content (filter pi-user-message? msgs)) "\n")
            ) ;content
           ) ;
        (check-true (string-contains? content "digest-summary"))
        (check-true (string-contains? content "recent-question"))
        (check-false (string-contains? content "old-history"))
      ) ;let
    ) ;let-values
  ) ;let*
  (rmtree dir)
) ;let*

(check-report)
