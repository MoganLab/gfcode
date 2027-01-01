;; resolve-resume-session-file
;; 解析需要恢复的会话文件路径。
;;
;; 语法
;; ----
;; (resolve-resume-session-file parsed sdir)
;;
;; 参数
;; ----
;; parsed : list?
;; 命令行解析后的参数 alist。
;;
;; sdir : (or string path)
;; 会话目录。
;;
;; 返回值
;; ----
;; (or string #f)
;; 需要恢复的会话文件路径；仅在未指定 --session（session-file）时返回 #f，新会话时亦如此。
;; 显式 --session 无法解析（文件不存在、是目录或 id 无匹配）时抛出 value-error，
;; 即使同时指定 --continue 也不会回退到 --continue 的最新会话。

(import (scheme base)
  (liii string)
  (liii check)
  (liii path)
  (liii shutil)
  (liii pi code core session-manager)
) ;import

(check-set-mode! 'report-failed)

;; resolve-resume-session-file：解析恢复来源（session-file / continue 优先级）
;; 显式 session-file 优先，其次 --continue 取目录最新会话，否则返回 #f

(let* ((sdir (path->string (path-join (path-temp-dir) "test-resolve-resume")))
       (older (path->string (path-join sdir "2026-10-01T00-00-00-000Z_older.jsonl")))
       (latest (path->string (path-join sdir "2026-10-02T00-00-00-000Z_latest.jsonl")))
      ) ;
  (when (file-exists? sdir)
    (rmtree sdir)
  ) ;when
  (path-mkdir sdir :parents #t :exist-ok #t)
  (save-session-header! older "older" "2026-10-01T00:00:00.000Z" "/work")
  (save-session-header! latest "latest" "2026-10-02T00:00:00.000Z" "/work")
  ;; session-file 优先于目录最新文件
  (check
    (resolve-resume-session-file `((session-file . ,older) (continue . #t)) sdir)
    =>
    older
  ) ;check
  ;; --session 传入存在的文件路径直接使用
  (check
    (resolve-resume-session-file `((session-file . ,latest)) sdir)
    =>
    latest
  ) ;check
  ;; --session 传入 path-value 时归一化为字符串路径
  (check
    (resolve-resume-session-file `((session-file . ,(path latest))) sdir)
    =>
    latest
  ) ;check
  ;; --session 传入部分会话 id 时，在会话目录中按 id 前缀匹配
  (check
    (resolve-resume-session-file `((session-file . "latest")) sdir)
    =>
    latest
  ) ;check
  ;; 显式 --session 无法解析时抛出 value-error，不回退到 --continue 最新会话
  (check-catch 'value-error
    (resolve-resume-session-file `((session-file . "nonexistent-id")
                                   (continue . #t))
      sdir
    ) ;resolve-resume-session-file
  ) ;check-catch
  (check-catch 'value-error
    (resolve-resume-session-file '((session-file . 123) (continue . #t)) sdir)
  ) ;check-catch
  (let ((msg #f))
    (catch 'value-error
      (lambda () (resolve-resume-session-file '((session-file . 123)) sdir))
      (lambda (tag . info) (set! msg (object->string info)))
    ) ;catch
    (check-true (string-contains? msg "123"))
  ) ;let
  ;; --continue 取目录内最新
  (check (resolve-resume-session-file '((continue . #t)) sdir) => latest)
  ;; 无恢复来源返回 #f
  (check-false (resolve-resume-session-file '() sdir))
  (rmtree sdir)
) ;let*

;; --session 传入不存在的路径或目录时抛出 value-error，不创建新文件也不回退
(let* ((sdir (path->string (path-join (path-temp-dir) "test-resolve-resume-missing-path"))
       ) ;sdir
       (missing (path->string (path-join sdir "missing.jsonl")))
      ) ;
  (when (file-exists? sdir)
    (rmtree sdir)
  ) ;when
  (path-mkdir sdir :parents #t :exist-ok #t)
  (let ((msgs '()))
    (for-each
      (lambda (v)
        (catch 'value-error
          (lambda () (resolve-resume-session-file `((session-file . ,v)) sdir))
          (lambda (tag . info) (set! msgs (cons (caar info) msgs)))
        ) ;catch
      ) ;lambda
      (list missing sdir)
    ) ;for-each
    (check (reverse msgs)
      =>
      (list (string-append "--session: session file not found: " missing)
        (string-append "--session: not a session file: " sdir)
      ) ;list
    ) ;check
  ) ;let
  (check-false (file-exists? missing))
  (rmtree sdir)
) ;let*

;; 目录不存在时 --continue 也返回 #f
(check-false
  (resolve-resume-session-file '((continue . #t))
    (path->string (path-join (path-temp-dir) "test-resolve-resume-missing"))
  ) ;resolve-resume-session-file
) ;check-false

(check-report)
