;; pi-write-model-files!
;; 将投影后的模型对象写入供应商目录。
;;
;; 语法
;; ----
;; (pi-write-model-files! config-dir models [replace! clean!])
;;
;; 参数
;; ----
;; config-dir 为配置目录；models 为模型对象向量；可注入替换、清理操作。
;;
;; 返回值
;; ----
;; 返回 completed、failed；预检失败抛 model-write-error，不修改任何文件。
(import (scheme base)
  (scheme file)
  (liii path)
  (liii json)
  (liii check)
  (liii tempfile)
  (liii os)
  (liii subprocess)
  (liii pi code config model-files)
  (liii pi code config model-writer)
) ;import
(check-set-mode! 'report-failed)

(define (batch . ids)
  (list->vector
    (map (lambda (id) (list (cons "id" id))) ids)
  ) ;list->vector
) ;define
(with-temp-dir
  (lambda (dir)
    (define root (path-join dir "models/gfcode-go-cn"))
    (define a (path-join root "ns/a.json"))
    (define b (path-join root "ns/b.json"))
    (define old (path-join root "legacy.json"))
    (define (run . ids)
      (pi-write-model-files! dir (apply batch ids))
    ) ;define
    (run)
    (check-false (path-exists? root))
    (path-mkdir (path-join root "ns") :parents #t)
    (path-write-text a "{\"optional\":true}")
    (path-write-text old "{\"id\":\"ns/a\"}")
    (for-each (lambda (id) (check-catch 'model-write-error (run "ns/a" id)))
      '("../x" "ns/.." "ns/" "/ns" "ns/A" "NS/b" "ns/a/b" "ns/a\\b" "ns/CON")
    ) ;for-each
    (for-each (lambda (text)
                (path-write-text b text)
                (check-catch 'model-write-error (run "ns/a" "ns/b"))
                (check (path-read-text a) => "{\"optional\":true}")
              ) ;lambda
      '("bad" "{\"id\":\"ns/c\"}")
    ) ;for-each
    (delete-file (path->string b))
    (check
      (cdr (assoc 'failed (pi-write-model-files! dir (batch "ns/a") (lambda args #f)))
      ) ;cdr
      =>
      "ns/a"
    ) ;check
    (check (path-read-text a) => "{\"optional\":true}")
    (check
      (cdr (assoc 'failed
             (pi-write-model-files! dir (batch "ns/a") :clean! (lambda args #f))
           ) ;assoc
      ) ;cdr
      =>
      "ns/a"
    ) ;check
    (check-true (path-exists? old))
    (run "ns/a" "ns/b")
    (check-false (path-exists? old))
    (let ((text (path-read-text a)))
      (run "ns/a")
      (check (path-read-text a) => text)
      (check-false (json-contains-key? (string->json text) "optional"))
    ) ;let
    (check-true (path-exists? b))
    (check (json-ref (%model-file dir "gfcode-go-cn" "ns/a") "id") => "ns/a")
    (unless (os-windows?)
      (let* ((link (path->string (path-join root "alias")))
             (proc
               (process-spawn (list "ln" "-s" (path->string (path-parent a)) link))
             ) ;proc
            ) ;
        (process-wait proc)
        (process-close proc)
        (check-catch 'model-write-error (run "alias/a"))
      ) ;let*
    ) ;unless
  ) ;lambda
) ;with-temp-dir

(check-report)
