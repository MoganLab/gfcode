;; extension-write 在写入之间被移除结尾换行后不得拼行
;; 同一运行时连续写入时，若在首条落盘后、再次 extension-write 前文件末尾的
;; 换行被移除，缓存已校验叶的 id 仍与该行一致，旧实现的快速路径会跳过
;; 记录边界检查，把第二条直接拼到首条 JSON 后，产生不可读的单行并丢失
;; 两条消息。修复后记录边界检查独立于父条目校验，末行缺换行时先补换行，
;; 新条目独占一行、首条保持可读。
;;
;; 语法
;; ----
;; (bind-extension-runtime cfg file) 写入首条消息后，移除文件末尾换行，
;; 再次 extension-write，断言两条消息均可被 pi-read-session-entries 恢复。
;;
;; 参数
;; ----
;; cfg : 含 tools 的基础配置。
;; file : 会话文件路径。
;;
;; 返回值
;; ----
;; 第二条 extension-write 返回新 id，文件每行均可解析，两条消息均被恢复。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii json)
  (liii path)
  (liii shutil)
  (liii uuid)
  (liii pi ai config runtime)
  (liii pi ai message)
  (liii pi code core session-entry)
  (liii pi code core session-manager)
  (liii pi code core extensions)
  (liii pi code core extensions runtime)
  (liii pi code core session-projection)
  (liii pi code core compaction session)
) ;import

(check-set-mode! 'report-failed)

(let* ((dir
         (path->string (path-join (path-temp-dir) (string-append "ext-no-newline-between-" (uuid4)))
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
        ;; 移除文件末尾换行，模拟两次写入之间末尾换行被破坏。
        (let* ((lines (path-read-lines file #t))
               (joined (apply string-append lines))
               (trim-len (string-length joined))
               (trimmed
                 (if
                   (and (> trim-len 0) (char=? (string-ref joined (- trim-len 1)) #\newline))
                   (substring joined 0 (- trim-len 1))
                   joined
                 ) ;if
               ) ;trimmed
               (port (open-output-file file "w"))
              ) ;
          (display trimmed port)
          (close-output-port port)
        ) ;let*
        (let ((id2
                (write (lambda (id parent ts)
                         (pi-session-message-entry id parent ts (pi-user-message "second"))
                       ) ;lambda
                ) ;write
              ) ;id2
             ) ;
          (check (string? id2) => #t)
          ;; 每行均可解析为 JSON 对象，无拼行造成的不可读记录。
          (let ((all-lines (path-read-lines file)))
            (check
              (every
                (lambda (line)
                  (let ((obj (catch #t (lambda () (string->json line)) (lambda _ #f))))
                    (and (json-object? obj) (assoc "id" obj))
                  ) ;let
                ) ;lambda
                all-lines
              ) ;every
              =>
              #t
            ) ;check
          ) ;let
          ;; 两条消息均被投影恢复，未因拼行而丢失。
          (let-values (((msgs state diag)
                        (pi-build-session-projection (pi-read-session-entries file) id2)
                       ) ;
                      ) ;
            (check (map pi-user-message-content msgs) => '("first" "second"))
          ) ;let-values
        ) ;let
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
