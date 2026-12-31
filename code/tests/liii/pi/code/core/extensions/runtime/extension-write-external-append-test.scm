;; extension-write 在已校验叶之后出现外部记录时不得补出空行
;; 同一运行时连续写入时，若在首条落盘后、再次 extension-write 前另一写入者
;; 向会话文件追加了一条完整的换行结尾记录，旧实现只检查已校验叶所在行
;; 是否为末行：其后已有外部内容，判定为非末行而补一个换行，产生非法空行
;; 记录，并使运行时缓存的行号错位。修复后已校验叶之后出现任何记录都视为
;; 缓存失效，回退全量校验，按实际文件末行判断是否需要补换行，不再拼出空行。
;;
;; 语法
;; ----
;; (bind-extension-runtime cfg file) 写入首条消息后，外部追加一条消息，
;; 再次 extension-write，断言文件每行均可解析、无空行、父子链正确。
;;
;; 参数
;; ----
;; cfg : 含 tools 的基础配置。
;; file : 会话文件路径。
;;
;; 返回值
;; ----
;; 第二条 extension-write 返回新 id，文件无空行，三条消息均被投影恢复。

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
         (path->string (path-join (path-temp-dir) (string-append "ext-external-append-" (uuid4)))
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
        ;; 另一写入者向会话追加一条完整的换行结尾记录，位于已校验叶之后。
        (let ((ext-id
                (append-session-entry-at-leaf! file
                  id1
                  (lambda (id parent ts)
                    (pi-session-message-entry id id1 ts (pi-user-message "external"))
                  ) ;lambda
                ) ;append-session-entry-at-leaf!
              ) ;ext-id
             ) ;
          (check (string? ext-id) => #t)
        ) ;let
        ;; 再次用同一运行时写入；修复前会补一个换行产生空行。
        (let ((id2
                (write (lambda (id parent ts)
                         (pi-session-message-entry id parent ts (pi-user-message "second"))
                       ) ;lambda
                ) ;write
              ) ;id2
             ) ;
          (check (string? id2) => #t)
          ;; 文件每行均可解析为 JSON 对象，无拼行或空行。
          (let ((lines (path-read-lines file)))
            (check
              (every
                (lambda (line)
                  (let ((obj (catch #t (lambda () (string->json line)) (lambda _ #f))))
                    (and (json-object? obj) (assoc "id" obj))
                  ) ;let
                ) ;lambda
                lines
              ) ;every
              =>
              #t
            ) ;check
            ;; 会话头 + first + external + second = 4 行，无空行。
            (check (length lines) => 4)
            ;; 无空行：修复前的错误补换行会产生空行，使该断言失败。
            (check
              (memq #f (map (lambda (l) (> (string-length l) 0)) lines))
              =>
              #f
            ) ;check
          ) ;let
          ;; 主分支投影恢复 first 与 second；external 为 id1 的分支兄弟，
          ;; 作为可解析记录存在于文件中但不在主路径上。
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
