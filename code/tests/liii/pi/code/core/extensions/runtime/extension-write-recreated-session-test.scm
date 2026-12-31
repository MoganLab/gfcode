;; extension-write 会话文件被重建后不得复用旧已校验叶节点
;; 运行时复用期间，若会话文件被删除并按同一路径重新写入会话头，
;; 旧缓存 leaf 在新文件中已不存在。后续 extension-write 必须重新校验父条目
;; 并拒绝写入 parentId 悬空的孤儿条目，而不能沿用上一批的已验证状态。
;;
;; 语法
;; ----
;; (bind-extension-runtime cfg file) 后用 extension-write 写入一条消息，
;; 随后删除 file 并调用 save-session-header! 重建文件，再次调用 extension-write。
;;
;; 参数
;; ----
;; cfg : 含 tools 的基础配置。
;; file : 会话文件路径。
;;
;; 返回值
;; ----
;; 第二次 extension-write 抛出 value-error，且重建后的文件中不新增条目。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii json)
  (liii path)
  (liii path stat)
  (liii shutil)
  (liii os)
  (liii uuid)
  (liii pi ai config runtime)
  (liii pi ai message)
  (liii pi code core session-entry)
  (liii pi code core session-manager)
  (liii pi code core extensions)
  (liii pi code core extensions runtime)
) ;import

(check-set-mode! 'report-failed)

(let* ((dir
         (path->string (path-join (path-temp-dir) (string-append "ext-recreate-leaf-" (uuid4)))
         ) ;path->string
       ) ;dir
       (file (path->string (path-join (path dir) "session.jsonl")))
      ) ;
  (path-mkdir (path dir) :parents #t :exist-ok #t)
  (dynamic-wind (lambda () #t)
    (lambda ()
      (save-session-header! file "s1" "2026-01-01T00:00:00.000Z" "/project")
      (let* ((cfg (bind-extension-runtime '((tools "bash")) file))
             (write (pi-cfg-ref cfg 'extension-write))
             (id1
               (write (lambda (id parent ts)
                        (pi-session-message-entry id parent ts (pi-user-message "first"))
                      ) ;lambda
               ) ;write
             ) ;id1
            ) ;
        (check (string? id1) => #t)
        (check (length (path-read-lines file)) => 2)
        (delete-file file)
        (save-session-header! file "s2" "2026-01-01T00:00:01.000Z" "/project")
        (check-catch 'value-error
          (write (lambda (id parent ts)
                   (pi-session-message-entry id parent ts (pi-user-message "second"))
                 ) ;lambda
          ) ;write
        ) ;check-catch
        (check (length (path-read-lines file)) => 1)
      ) ;let*
    ) ;lambda
    (lambda ()
      (when (file-exists? file)
        (delete-file file)
      ) ;when
      (when (path-exists? dir)
        (rmtree dir #t)
      ) ;when
    ) ;lambda
  ) ;dynamic-wind
) ;let*

;; 会话文件被等大小重写、且修改时间被还原为旧值后，运行时不得复用旧已校验叶节点。
;; 仅凭 (size mtime) 无法区分这种重写：旧实现会沿用缓存 verified 状态跳过父条目
;; 校验，从而写入 parentId 悬空的孤儿条目。修复后状态同时纳入 ctime，重写改变
;; 的 inode 变更时间使缓存失效，必须重新校验并拒绝写入。
;;
;; 参数
;; ----
;; file : 预先写入会话头与一条消息的会话文件；重写为等大小的新会话后再次写入。
;;
;; 返回值
;; ----
;; 第二次 extension-write 抛出 value-error，且重写后的文件中不新增条目。
;; POSIX 下用 touch -m 还原 mtime 以构造 (size mtime) 不可区分场景；
;; Windows 下 mtime 为高精度浮点，等大小重写本身即可使缓存失效，故不还原 mtime。

(define (file-size p)
  (let ((st (path-stat p)))
    (path-stat-size st)
  ) ;let
) ;define

(define (restore-mtime! p mtime)
  (unless (os-windows?)
    (let* ((secs (exact (floor mtime)))
           (cmd (string-append "touch -m -d @" (number->string secs) " " p))
          ) ;
      (os-call cmd)
    ) ;let*
  ) ;unless
) ;define
(let* ((dir
         (path->string (path-join (path-temp-dir) (string-append "ext-resize-rewrite-" (uuid4)))
         ) ;path->string
       ) ;dir
       (file (path->string (path-join (path dir) "session.jsonl")))
      ) ;
  (path-mkdir (path dir) :parents #t :exist-ok #t)
  (dynamic-wind (lambda () #t)
    (lambda ()
      (save-session-header! file "s1" "2026-01-01T00:00:00.000Z" "/project")
      (let* ((cfg (bind-extension-runtime '((tools "bash")) file))
             (write (pi-cfg-ref cfg 'extension-write))
             (id1
               (write (lambda (id parent ts)
                        (pi-session-message-entry id parent ts (pi-user-message "first"))
                      ) ;lambda
               ) ;write
             ) ;id1
             (old-mtime (path-stat-mtime (path-stat file)))
             (old-size (file-size file))
            ) ;
        (check (string? id1) => #t)
        (check (length (path-read-lines file)) => 2)
        ;; 以全新的会话头与不同的消息重写文件，填充至与原文件完全相同的字节大小。
        (delete-file file)
        (save-session-header! file "s2" "2026-01-01T00:00:00.000Z" "/project")
        ;; 先用空内容写出一条消息行，按文件实际字节差值填充内容，使总字节与原文件一致。
        (let* ((probe (pi-session-message-entry "leaf-not-in-file"
                        'null
                        "2026-01-01T00:00:00.000Z"
                        (pi-user-message "")
                      ) ;pi-session-message-entry
               ) ;probe
               (probe-line (json->string (pi-session-entry->json probe)))
               (port (open-output-file file "a"))
              ) ;
          (display probe-line port)
          (newline port)
          (close-output-port port)
        ) ;let*
        (let ((probe-total (file-size file)))
          (delete-file file)
          (save-session-header! file "s2" "2026-01-01T00:00:00.000Z" "/project")
          (let* ((pad-len (max 0 (- old-size probe-total)))
                 (pad (make-string pad-len #\x))
                 (msg (pi-session-message-entry "leaf-not-in-file"
                        'null
                        "2026-01-01T00:00:00.000Z"
                        (pi-user-message pad)
                      ) ;pi-session-message-entry
                 ) ;msg
                 (msg-line (json->string (pi-session-entry->json msg)))
                 (port (open-output-file file "a"))
                ) ;
            (display msg-line port)
            (newline port)
            (close-output-port port)
          ) ;let*
        ) ;let
        ;; 在 POSIX 下还原 mtime，构造 (size mtime) 与缓存一致的不可区分场景。
        (restore-mtime! file old-mtime)
        (check (file-size file) => old-size)
        (check-catch 'value-error
          (write (lambda (id parent ts)
                   (pi-session-message-entry id parent ts (pi-user-message "second"))
                 ) ;lambda
          ) ;write
        ) ;check-catch
        ;; 重写后的文件仅含会话头与重写写入的那一条消息，未新增孤儿条目。
        (check (length (path-read-lines file)) => 2)
      ) ;let*
    ) ;lambda
    (lambda ()
      (when (file-exists? file)
        (delete-file file)
      ) ;when
      (when (path-exists? dir)
        (rmtree dir #t)
      ) ;when
    ) ;lambda
  ) ;dynamic-wind
) ;let*

(check-report)
