;; extension-write 会话路径为符号链接时不得复用旧已校验叶节点
;; POSIX 下 path-stat 返回符号链接自身元数据，替换其目标文件后链接
;; 元数据不变。仅凭文件元数据缓存的旧实现会跳过父条目校验，写入
;; parentId 悬空的孤儿条目。修复后运行时按行号读取实际目标文件内容
;; 校验已校验叶 id，目标被替换使行内容变化，校验失败回退全量校验。
;;
;; 语法
;; ----
;; (bind-extension-runtime cfg link) 写入首条消息后，替换 link 指向的
;; 目标文件（保留符号链接），再次 extension-write。
;;
;; 参数
;; ----
;; cfg : 含 tools 的基础配置。
;; link : 指向会话文件 target.jsonl 的符号链接路径。
;;
;; 返回值
;; ----
;; 第二次 extension-write 抛出 value-error，替换后的目标文件不新增条目。
;; POSIX 下通过 ln -s 创建符号链接并构造该场景；Windows 下符号链接创建
;; 常需管理员权限，故跳过。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii json)
  (liii os)
  (liii path)
  (liii path stat)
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

(define (make-symlink! target link)
  (if (os-windows?)
    (os-call (string-append "cmd /c mklink \"" link "\" \"" target "\""))
    (os-call (string-append "ln -s \"" target "\" \"" link "\""))
  ) ;if
) ;define

(let* ((dir
         (path->string (path-join (path-temp-dir) (string-append "ext-symlink-" (uuid4)))
         ) ;path->string
       ) ;dir
       (target (path->string (path-join (path dir) "target.jsonl")))
       (link (path->string (path-join (path dir) "link.jsonl")))
      ) ;
  (path-mkdir (path dir) :parents #t :exist-ok #t)
  (dynamic-wind (lambda () #t)
    (lambda ()
      (cond ((os-windows?)
             ;; Windows 下符号链接创建常需管理员权限/开发者模式，CI 不可靠，跳过。
             (check 'skipped => 'skipped)
            ) ;
            (else (save-session-header! target "s1" "2026-01-01T00:00:00.000Z" "/project")
              (make-symlink! target link)
              (let ((st (path-stat link)))
                (unless (path-stat-symlink? st)
                  (error 'test-error "cannot create symlink for test")
                ) ;unless
              ) ;let
              (let* ((cfg (bind-extension-runtime '((tools "bash")) link))
                     (write (pi-cfg-ref cfg 'extension-write))
                     (id1
                       (write (lambda (id parent ts)
                                (pi-session-message-entry id parent ts (pi-user-message "first"))
                              ) ;lambda
                       ) ;write
                     ) ;id1
                    ) ;
                (check (string? id1) => #t)
                (check (length (path-read-lines target)) => 2)
                ;; 替换目标文件：保留符号链接，重建为全新的会话头。
                (delete-file target)
                (save-session-header! target "s2" "2026-01-01T00:00:00.000Z" "/project")
                (check-catch 'value-error
                  (write (lambda (id parent ts)
                           (pi-session-message-entry id parent ts (pi-user-message "second"))
                         ) ;lambda
                  ) ;write
                ) ;check-catch
                ;; 目标仅含新会话头，未新增孤儿条目。
                (check (length (path-read-lines target)) => 1)
              ) ;let*
            ) ;else
      ) ;cond
    ) ;lambda
    (lambda ()
      (when (file-exists? link)
        (delete-file link)
      ) ;when
      (when (file-exists? target)
        (delete-file target)
      ) ;when
      (when (path-exists? dir)
        (rmtree dir #t)
      ) ;when
    ) ;lambda
  ) ;dynamic-wind
) ;let*

(check-report)
