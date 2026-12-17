;; %persist-runtime!
;; 落盘本回合新增消息：扩展运行时提供 extension-write 时走扩展写入（维护
;; leaf / 父链），缺失时退回 persist-new-messages! 写 extension-file。
;;
;; 语法
;; ----
;; (%persist-runtime! cfg messages)
;;
;; 参数
;; ----
;; cfg : alist
;; 运行配置 alist；可含 extension-write / extension-saved? / extension-file。
;; messages : list
;; 本回合新增消息列表（调用方已按已落盘计数 drop 过）。
;;
;; 返回值
;; ----
;; unspecified
;; 无返回值；cfg 缺扩展运行时键时不得抛异常。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii path)
  (liii string)
  (liii pi ai message)
  (liii pi code core compaction session)
  (liii pi code core session-entry)
  (liii pi code core session-manager)
  (liii pi code modes flow)
) ;import

(check-set-mode! 'report-failed)

(define SFILE
  (path->string (path-join (path-temp-dir) "pi-persist-runtime-test.jsonl"))
) ;define

(define (%reset-session! file)
  (when (file-exists? file)
    (path-unlink (path file))
  ) ;when
  (save-session-header! file "persist-runtime-test" "2026-01-01T00:00:00.000Z"
    "/tmp"
  ) ;save-session-header!
) ;define

;; 执行不抛异常即视为通过

(define (%no-raise thunk)
  (catch #t (lambda () (thunk) 'ok) (lambda args 'raised))
) ;define

;; 1. 有 extension-write + extension-saved?：已投递消息不再写，未投递消息
;; 交给 extension-write（由它维护 leaf / 父链），本函数不直接碰会话文件。
(%reset-session! SFILE)

(let* ((msg-a (pi-user-message "delivered"))
       (msg-b (pi-user-message "fresh"))
       (written '())
       (cfg
         (list (cons 'extension-saved? (lambda (msg) (eq? msg msg-a)))
           (cons 'extension-write
             (lambda (build)
               (set! written
                 (cons (build "id-1" "parent-1" "2026-01-01T00:00:01.000Z") written)
               ) ;set!
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;cfg
      ) ;
  (check
    (%no-raise (lambda () (%persist-runtime! cfg (list msg-a msg-b))))
    =>
    'ok
  ) ;check
  ;; 只有未投递的 msg-b 触发一次写入
  (check (length written) => 1)
  (check-true (pi-session-message-entry? (car written)))
  (check (pi-session-message-entry-id (car written)) => "id-1")
  (check (pi-session-message-entry-parent-id (car written)) => "parent-1")
  (check-true (eq? (pi-session-message-entry-message (car written)) msg-b))
  ;; 走扩展写入时不写会话文件
  (check (length (pi-read-session-entries SFILE)) => 1)
) ;let*

;; 2. 缺 extension-write、有 extension-file：退回 persist-new-messages!，
;; 消息仍须落盘（会话头 + 1 条 message），且不得 type-error。
(%reset-session! SFILE)

(let ((cfg (list (cons 'extension-file SFILE))))
  (check
    (%no-raise
      (lambda () (%persist-runtime! cfg (list (pi-user-message "fallback-msg"))))
    ) ;%no-raise
    =>
    'ok
  ) ;check
  (let ((entries (pi-read-session-entries SFILE)))
    (check (length entries) => 2)
    (check (cdr (assoc "type" (cadr entries))) => "message")
    (check
      (cdr
        (assoc "role" (cdr (assoc "message" (cadr entries))))
      ) ;cdr
      =>
      "user"
    ) ;check
    (check-true
      (string-contains
        (cdr
          (assoc "content" (cdr (assoc "message" (cadr entries))))
        ) ;cdr
        "fallback-msg"
      ) ;string-contains
    ) ;check-true
  ) ;let
) ;let

;; 3. 缺 extension-write 且 extension-file 为 #f：不抛异常（无可落盘目标时
;; 静默跳过，而不是以 type-error 打断本回合）。
(let ((cfg (list (cons 'extension-file #f))))
  (check
    (%no-raise
      (lambda () (%persist-runtime! cfg (list (pi-user-message "nowhere"))))
    ) ;%no-raise
    =>
    'ok
  ) ;check
) ;let

;; 4. 有 extension-write 但缺 extension-saved?：无投递判据可用，按未投递
;; 处理，全部消息交给 extension-write（对齐 compaction/flow.scm 语义）。
(let* ((written '())
       (cfg
         (list
           (cons 'extension-write
             (lambda (build)
               (set! written (cons (build "id-2" #f "2026-01-01T00:00:02.000Z") written))
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;cfg
      ) ;
  (check
    (%no-raise
      (lambda ()
        (%persist-runtime! cfg (list (pi-user-message "a") (pi-user-message "b")))
      ) ;lambda
    ) ;%no-raise
    =>
    'ok
  ) ;check
  (check (length written) => 2)
) ;let*

(check-report)
