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
  (liii path)
  (liii shutil)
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
         (path->string
           (path-join (path-temp-dir) (string-append "ext-recreate-leaf-" (uuid4)))
         ) ;path-join
       ) ;dir
       (file (path->string (path-join (path dir) "session.jsonl")))
      ) ;
  (path-mkdir (path dir) :parents #t :exist-ok #t)
  (dynamic-wind (lambda () #t)
    (lambda ()
      (save-session-header! file "s1" "2026-01-01T00:00:00.000Z" "/project")
      (let* ((cfg (bind-extension-runtime '((tools "bash")) file))
             (write (pi-cfg-ref cfg 'extension-write))
             (id1 (write
                    (lambda (id parent ts)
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
          (write
            (lambda (id parent ts)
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

(check-report)
