;; extension-write 会话文件在写入之间被替换后不得复用旧已校验叶节点
;; 追加首条后、下次写入前，若另一进程把会话文件替换为大小/时间戳/行数
;; 均不同的全新文件，仅凭文件元数据快照（size mtime ctime）的旧缓存
;; 无法感知替换。修复后运行时按行号读取实际文件内容校验已校验叶 id，
;; 行号越界或 id 不符都会回退全量校验并拒绝写入 parentId 悬空的孤儿条目。
;;
;; 语法
;; ----
;; (bind-extension-runtime cfg file) 写入首条消息后，替换 file 为全新的
;; 短会话头（行数与首条不同），再次 extension-write。
;;
;; 参数
;; ----
;; cfg : 含 tools 的基础配置。
;; file : 会话文件路径。
;;
;; 返回值
;; ----
;; 第二次 extension-write 抛出 value-error，替换后的文件不新增条目。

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
) ;import

(check-set-mode! 'report-failed)

(let* ((dir
         (path->string (path-join (path-temp-dir) (string-append "ext-replaced-" (uuid4)))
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
        ;; 用全新的、行数更少的会话头替换文件，模拟写入之间会话被替换。
        ;; 旧缓存的已校验叶行号将越界，内容校验回退全量校验。
        (delete-file file)
        (save-session-header! file "s2" "2026-12-25T00:00:00.000Z" "/another")
        (check-catch 'value-error
          (write (lambda (id parent ts)
                   (pi-session-message-entry id parent ts (pi-user-message "second"))
                 ) ;lambda
          ) ;write
        ) ;check-catch
        ;; 替换后的文件仅含新会话头，未新增孤儿条目。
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
