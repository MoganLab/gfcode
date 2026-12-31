;; extension-write 不得仅凭文件元数据复用旧已校验叶节点
;; 缓存命中只比对 (size mtime ctime) 时，等大小重写最后一行的 id 后三项元数据
;; 仍可能完全一致（Windows 下 ctime 为创建时间不变，或粗粒度时间戳文件系统），
;; 此时旧缓存 leaf 在文件中已不存在，后续 extension-write 必须重新校验父条目
;; 并拒绝写入 parentId 悬空的孤儿条目。
;;
;; 修复后缓存额外记录已校验叶所在行号与 id，快速路径按行号读取该行并校验其 id
;; 与缓存值一致；等大小 id 替换使行内容变化，校验失败回退全量校验并拒绝写入。
;;
;; 语法
;; ----
;; (bind-extension-runtime cfg file) 写入首条消息后，等大小替换末行 id，
;; 再尝试 extension-write。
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
         (path->string (path-join (path-temp-dir) (string-append "ext-id-swap-" (uuid4)))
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
             (lines (path-read-lines file))
             (last-line (car (reverse lines)))
             (obj (string->json last-line))
             (swapped-id (uuid4))
             (swapped-obj (json-set obj "id" swapped-id))
             (swapped-line (json->string swapped-obj))
            ) ;
        (check (string? id1) => #t)
        (check (length lines) => 2)
        ;; 仅替换末行 id，保持其余内容不变；若新 id 与旧 id 字节长度不同，
        ;; 用填充补齐使总文件大小与原文件一致，构造元数据不可区分场景。
        (let* ((len-diff (- (string-length last-line) (string-length swapped-line)))
               (padded-id
                 (if (= len-diff 0)
                   swapped-id
                   (string-append swapped-id (make-string (abs len-diff) #\z))
                 ) ;if
               ) ;padded-id
               (padded-line (json->string (json-set obj "id" padded-id)))
               (head-lines (reverse (cdr (reverse lines))))
               (port (open-output-file file "w"))
              ) ;
          (for-each (lambda (l) (display l port) (newline port)) head-lines)
          (display padded-line port)
          (newline port)
          (close-output-port port)
        ) ;let*
        (check-catch 'value-error
          (write (lambda (id parent ts)
                   (pi-session-message-entry id parent ts (pi-user-message "second"))
                 ) ;lambda
          ) ;write
        ) ;check-catch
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
